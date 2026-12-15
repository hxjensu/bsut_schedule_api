# frozen_string_literal: true

require "bcrypt"
require "dry/monads"

module Authentication
  module Operations
    module Passwords
      # Changes the authenticated account's own password. Security guarantees:
      #   1. Re-authenticates with current_password before accepting the change.
      #   2. Clears `must_change_password` flag in the DB.
      #   3. Revokes ALL refresh tokens for the account so other sessions cannot
      #      obtain a new access token (which would carry the cleared flag).
      #   4. Issues a fresh token pair — the caller receives new credentials
      #      immediately, avoiding a forced re-login for the current session.
      #
      # The new access token carries `must_change_password: false`, making the
      # must_change_password gate transparent to the caller immediately after.
      class Update
        include Dry::Monads[:result]

        include Deps[
          account_repo:  "repos.account_repo",
          refresh_store: "auth.refresh_store",
          token_codec:   "auth.token_codec",
          contract:      "contracts.passwords.update_contract",
          logger:        "logger"
        ]

        def call(account_id:, params:)
          validation = contract.call(params)
          return Failure(validation.errors.to_h) if validation.failure?

          # Verify the current password after obtaining the same lock used by
          # administrator password resets and account status changes. Otherwise
          # an in-flight self-service request could overwrite a newer reset.
          session_store_error = nil
          result = account_repo.with_account_management_lock do
            account = account_repo.by_id(account_id)
            next Failure(:not_found) unless account
            next Failure(:account_disabled) unless account.active?
            next Failure(:invalid_current_password) unless account.password_matches?(validation[:current_password])

            account_repo.update(account_id,
              password_digest:      BCrypt::Password.create(validation[:new_password]),
              must_change_password: false)
            account_repo.increment_session_version(account_id)
            account_repo.record_security_audit(actor_id: account_id, action: "account.password_change",
                                               entity_id: account_id,
                                               before_data: account.public_attributes,
                                               after_data: account_repo.by_id(account_id).public_attributes)
            updated_account = account_repo.by_id(account_id)

            # Redis is required for the new refresh session. Do both Redis writes
            # before committing the password change so a Redis outage rolls back
            # the database update instead of returning an ambiguous success/failure.
            begin
              refresh_store.revoke_all_for_account(account_id)
              refresh_token = refresh_store.issue(account_id, session_version: updated_account.session_version)
              access_token = token_codec.encode(updated_account.token_claims)
            rescue Redis::BaseError, ConnectionPool::TimeoutError => error
              session_store_error = error
              raise Sequel::Rollback
            end

            Success(
              access_token:,
              refresh_token:,
              token_type: "Bearer",
              expires_in: token_codec.ttl
            )
          end
          if session_store_error
            logger.warn("password_change_session_service_unavailable", account_id: account_id.to_s,
                        exception_class: session_store_error.class.name)
            return Failure(:session_store_unavailable)
          end

          return result if result.failure?
          result
        end
      end
    end
  end
end
