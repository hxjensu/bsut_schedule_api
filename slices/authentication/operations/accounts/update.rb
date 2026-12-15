# frozen_string_literal: true

require "bcrypt"
require "securerandom"
require "dry/monads"

module Authentication
  module Operations
    module Accounts
      # Updates mutable account fields and, when `scopes` is supplied, replaces the account's
      # scope memberships wholesale.
      class Update
        include Dry::Monads[:result]

        include Deps[
          account_repo: "repos.account_repo",
          scope_repo: "repos.account_scope_repo",
          grant_repo: "repos.account_permission_grant_repo",
          contract: "contracts.accounts.update_contract",
          refresh_store: "auth.refresh_store",
          logger: "logger"
        ]

        def call(id, params, actor_id: nil, actor_role: nil, actor_kafedra_ids: [])
          validation = contract.call(params)
          return Failure(validation.errors.to_h) if validation.failure?

          attrs = validation.to_h[:account]
          generated_password = attrs[:generate_password] ? SecureRandom.urlsafe_base64(18) : nil
          if generated_password
            attrs = attrs.merge(password: generated_password)
            attrs.delete(:generate_password)
          end
          if attrs[:email]
            normalized_email = attrs[:email].downcase.strip
            owner = account_repo.find_by_email(normalized_email)
            return Failure(:email_taken) if owner && owner.id.to_s != id.to_s
            attrs = attrs.merge(email: normalized_email)
          end
          outcome = account_repo.with_account_management_lock do
            actor = account_repo.by_id(actor_id) unless actor_id.to_s.empty?
            next Failure(:forbidden) unless actor&.active? && actor.roles.include?("super_admin")
            current = account_repo.by_id(id)
            next Failure(:not_found) unless current
            next Failure(:invalid_account_scope) unless valid_effective_state?(current, attrs)
            scopes = attrs.key?(:scopes) ? attrs[:scopes] : current.scopes
            next Failure(:invalid_account_scope) unless scope_repo.valid_scope_references?(scopes)
            grants = APIGeteway::Auth::PermissionGrants.effective(attrs, current)
            next Failure(:invalid_account_scope) unless grant_repo.valid_scope_references?(grants)
            guard_lockout!(target_id: id, actor_id:, current:, attrs:)
            before_data = current.public_attributes
            apply_field_changes(id, attrs)
            replace_scopes(id, attrs[:scopes]) if attrs.key?(:scopes)
            grant_repo.replace_for_account(id, grants) if attrs.key?(:permission_grants)
            account_repo.increment_session_version(id)
            after_data = account_repo.by_id(id).public_attributes
            account_repo.record_security_audit(actor_id:, action: "account.update", entity_id: id,
                                               before_data:, after_data:)
            Success(account_repo.by_id(id))
          end
          return outcome if outcome.failure?

          # Role, status, password, teacher and scope changes must not leave
          # previously issued refresh sessions able to mint new credentials.
          revoke_refresh_sessions_best_effort(id)

          result = { account: outcome.value! }
          result[:initial_password] = generated_password if generated_password
          Success(result)
        end

        private

        # Database session versions are authoritative. Redis revocation only cleans
        # up stale refresh records, so an outage must not turn a committed account
        # change into an apparent failed mutation.
        def revoke_refresh_sessions_best_effort(account_id)
          refresh_store.revoke_all_for_account(account_id)
        rescue Redis::BaseError, ConnectionPool::TimeoutError => error
          logger.warn("refresh_token_cleanup_failed", account_id: account_id.to_s,
                      exception_class: error.class.name)
        end

        def valid_effective_state?(current, attrs)
          roles = APIGeteway::Auth::RoleSet.effective(attrs, current)
          teacher_id = attrs.fetch(:teacher_id, current.teacher_id)
          scopes = attrs.key?(:scopes) ? Array(attrs[:scopes]) : current.scopes
          APIGeteway::Auth::RoleSet.valid_state?(roles:, teacher_id:, scopes:)
        end

        def guard_lockout!(target_id:, actor_id:, current:, attrs:)
          effective_roles = APIGeteway::Auth::RoleSet.effective(attrs, current)
          effective_status = attrs.fetch(:status, current.status).to_s
          remains_super_admin = effective_roles.include?("super_admin") && effective_status == "active"

          if actor_id.to_s == target_id.to_s && !remains_super_admin
            raise AccountSafetyError, :self_lockout
          end

          was_active_super_admin = current.roles.include?("super_admin") && current.status.to_s == "active"
          if was_active_super_admin && !remains_super_admin && account_repo.active_super_admin_count <= 1
            raise AccountSafetyError, :last_super_admin
          end
        end

        def apply_field_changes(id, attrs)
          changes = {}
          changes[:email]      = attrs[:email]       if attrs.key?(:email)
          changes[:status]     = attrs[:status]     if attrs.key?(:status)
          if attrs.key?(:roles) || attrs.key?(:role)
            roles = APIGeteway::Auth::RoleSet.effective(attrs)
            changes[:roles] = roles
            changes[:role] = roles.first
          end
          changes[:teacher_id] = attrs[:teacher_id]  if attrs.key?(:teacher_id)
          if attrs[:password]
            changes[:password_digest] = BCrypt::Password.create(attrs[:password])
            changes[:must_change_password] = true
          end
          account_repo.update(id, changes) unless changes.empty?
        rescue ROM::SQL::UniqueConstraintError
          raise ROM::SQL::UniqueConstraintError # re-raise for the action to handle
        end

        def replace_scopes(id, scopes)
          scope_repo.delete_for_account(id)
          Array(scopes).each do |scope|
            scope_repo.create(account_id: id, faculty_id: scope[:faculty_id], kafedra_id: scope[:kafedra_id])
          end
        end

        AccountSafetyError = Class.new(StandardError)
      end
    end
  end
end
