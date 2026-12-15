# frozen_string_literal: true

module Authentication
  module Actions
    module Concerns
      module ResponseHelpers
        def render_json(response, payload, status: 200)
          response.format = :json
          response.status = status
          response.body = payload.is_a?(String) ? payload : payload.to_json
        end

        def render_serialized(response, serializer, resource, status: 200, options: {})
          response.format = :json
          response.status = status
          response.body = serializer.new(resource, options).serializable_hash.to_json
        end

        # Maps an operation Failure into a meaningful HTTP status + body. Auth errors are
        # deliberately vague (no account enumeration) while validation errors are detailed.
        def render_failure(response, failure)
          status, body = failure_to_response(failure)
          render_json(response, body, status: status)
        end

        private

        def failure_to_response(failure)
          case failure
          when :invalid_credentials   then [401, { error: "invalid email or password" }]
          when :account_disabled            then [403, { error: "account is disabled" }]
          when :invalid_current_password    then [422, { error: "current password is incorrect" }]
          when :invalid_refresh_token then [401, { error: "invalid or expired refresh token" }]
          when :account_not_found     then [401, { error: "account no longer exists" }]
          when :session_store_unavailable then [503, { error: "session service is unavailable; password change was not applied" }]
          when :email_taken           then [422, { error: "email is already taken", code: "email_taken" }]
          when :self_lockout          then [422, { error: "cannot disable or demote the current account" }]
          when :last_super_admin      then [422, { error: "at least one active super_admin account is required" }]
          when :invalid_account_scope then [422, { error: "role, teacher and scope assignments are inconsistent" }]
          when :not_found             then [404, { error: "not found" }]
          when Hash                   then [422, { errors: failure }]
          else [422, { error: failure.to_s }]
          end
        end
      end
    end
  end
end
