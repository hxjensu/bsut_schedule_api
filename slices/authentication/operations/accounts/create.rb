# frozen_string_literal: true

require "bcrypt"
require "securerandom"
require "dry/monads"

module Authentication
  module Operations
    module Accounts
      # Provisions a new account plus its scope memberships. super_admin-only at the
      # action layer; this operation owns validation, hashing, and the multi-table write.
      #
      # If `password` is omitted in params, a high-entropy password is generated and
      # returned ONCE in the Success value under `:initial_password`. The account is
      # created with `must_change_password: true` in that case.
      #
      # For teacher-role accounts, `teacher_id` links the account to an existing teacher
      # record. Uniqueness of teacher_id is enforced by the DB partial-unique index;
      # the operation maps the constraint violation to a descriptive Failure.
      class Create
        include Dry::Monads[:result]

        include Deps[
          account_repo: "repos.account_repo",
          scope_repo:   "repos.account_scope_repo",
          grant_repo:   "repos.account_permission_grant_repo",
          contract:     "contracts.accounts.create_contract"
        ]

        def call(params, actor_id: nil)
          actor = account_repo.by_id(actor_id) unless actor_id.to_s.empty?
          return Failure(:forbidden) unless actor&.active? && actor.roles.include?("super_admin")
          validation = contract.call(params)
          return Failure(validation.errors.to_h) if validation.failure?

          attrs = validation.to_h[:account]
          roles = APIGeteway::Auth::RoleSet.effective(attrs)
          grants = APIGeteway::Auth::PermissionGrants.effective(attrs)
          scopes = Array(attrs[:scopes]).uniq { |scope| [scope[:faculty_id], scope[:kafedra_id]] }
          return Failure(:invalid_account_scope) unless scope_repo.valid_scope_references?(scopes)
          return Failure(:invalid_account_scope) unless grant_repo.valid_scope_references?(grants)
          email = attrs[:email].downcase.strip
          return Failure(:email_taken) if account_repo.find_by_email(email)

          generated_password, must_change = resolve_password(attrs[:password])
          password_digest = BCrypt::Password.create(generated_password)

          account = account_repo.with_account_management_lock do
            actor = account_repo.by_id(actor_id) unless actor_id.to_s.empty?
            next nil unless actor&.active? && actor.roles.include?("super_admin")
            created = account_repo.create(
              email:                email,
              password_digest:      password_digest,
              role:                 roles.first,
              roles:                roles,
              status:               "active",
              teacher_id:           attrs[:teacher_id],
              must_change_password: must_change
            )
            create_scopes(created.id, scopes)
            grant_repo.replace_for_account(created.id, grants)
            after_data = account_repo.by_id(created.id).public_attributes
            account_repo.record_security_audit(actor_id:, action: "account.create", entity_id: created.id,
                                               before_data: nil, after_data:)
            created
          end
          return Failure(:forbidden) unless account

          full_account = account_repo.by_id(account.id)
          result = { account: full_account }
          result[:initial_password] = generated_password if must_change

          Success(result)
        rescue ROM::SQL::UniqueConstraintError => e
          if e.message.include?("accounts_teacher_id_unique_idx")
            Failure(:teacher_id_taken)
          elsif e.message.include?("account_scopes_unique_idx")
            Failure(:invalid_account_scope)
          else
            Failure(:email_taken)
          end
        end

        private

        # Returns [plain_password, must_change_password].
        # When the caller supplies a password, the account is created normally.
        # When omitted, a high-entropy password is generated and must_change_password
        # is set to true so the gate forces a change on first use.
        def resolve_password(supplied)
          if supplied.nil? || supplied.to_s.empty?
            [SecureRandom.urlsafe_base64(18), true]
          else
            [supplied, false]
          end
        end

        def create_scopes(account_id, scopes)
          scopes.each do |scope|
            scope_repo.create(
              account_id: account_id,
              faculty_id: scope[:faculty_id],
              kafedra_id: scope[:kafedra_id]
            )
          end
        end
      end
    end
  end
end
