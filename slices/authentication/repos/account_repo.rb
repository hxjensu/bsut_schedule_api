# frozen_string_literal: true

module Authentication
  module Repos
    class AccountRepo < Authentication::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      # Emails are normalised to lowercase on write, so an exact match is also
      # case-insensitive (the DB additionally enforces a unique lower(email) index).
      def find_by_email(email)
        accounts.combine(:account_scopes, :account_permission_grants).where(email: email.to_s.downcase).first
      end

      def by_id(id)
        accounts.combine(:account_scopes, :account_permission_grants).where(id: id).first
      end

      def active_super_admin_count
        accounts.where(status: "active").where(Sequel.lit("'super_admin' = ANY(roles)")).count
      end

      # Serialize privileged account mutations, including their authorization reads.
      # A transaction-scoped advisory lock is released automatically on rollback.
      def with_account_management_lock
        transaction do
          accounts.dataset.db.get(Sequel.function(:pg_advisory_xact_lock, 724_190_281))
          yield
        end
      end

      def increment_session_version(id)
        accounts.dataset.where(id: id).update(session_version: Sequel[:session_version] + 1)
      end

      def record_security_audit(actor_id:, action:, entity_id:, before_data:, after_data:)
        accounts.dataset.db[:security_audit_events].insert(
          actor_account_id: actor_id,
          action: action,
          entity_type: "account",
          entity_id: entity_id.to_s,
          before_data: before_data.nil? ? nil : Sequel.pg_jsonb(before_data),
          after_data: after_data.nil? ? nil : Sequel.pg_jsonb(after_data)
        )
      end

      def delete_with_upload_guard(id, actor_id:)
        account_id = id.to_s

        with_account_management_lock do
          actor = by_id(actor_id)
          next({ status: :forbidden }) unless actor&.active? && actor.roles.include?("super_admin")
          next({ status: :self_lockout }) if actor_id.to_s == account_id
          account = accounts.dataset.where(id: account_id).for_update.first
          next({ status: :missing }) unless account

          dependencies = {
            excel_files: accounts.dataset.db[:excel_files].where(uploaded_by_account_id: account_id).count,
            media_files: accounts.dataset.db[:media_files].where(uploaded_by_account_id: account_id).count
          }
          next({ status: :blocked, account:, dependencies: }) if dependencies.values.any?(&:positive?)

          before_data = by_id(account_id).public_attributes
          deleted = accounts.dataset.where(id: account_id).delete
          if deleted.positive?
            record_security_audit(actor_id:, action: "account.delete", entity_id: account_id,
                                  before_data:, after_data: nil)
            { status: :deleted, account: }
          else
            { status: :missing }
          end
        end
      end

      def all_recent(page:, per_page:, query: nil, role: nil, status: nil)
        relation = accounts.combine(:account_scopes, :account_permission_grants)
        relation = relation.where(Sequel.ilike(:email, "%#{query}%")) if query.to_s.strip != ""
        relation = relation.where(Sequel.lit("? = ANY(roles)", role)) if role.to_s.strip != ""
        relation = relation.where(status:) if status.to_s.strip != ""
        relation.order { created_at.desc }.page(page).per_page(per_page).to_a
      end
    end
  end
end
