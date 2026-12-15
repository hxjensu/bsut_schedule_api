# auto_register: false
# frozen_string_literal: true

module Admin
  module Actions
    module Me
      # Base action for all self-service /admin/me/* endpoints.
      #
      # Inherits the full Admin::Action chain (token authentication + authorization).
      # All subclasses declare `authorize_as resource: "me", action: :read` which is
      # whitelisted in Authorizer::SELF_SERVICE_READABLE — allowing teacher (and future
      # student) accounts while blocking everything else at the authorizer level.
      #
      # A secondary guard here ensures the account has a valid teacher_id link.
      # An admin account that holds no teacher_id but somehow reaches a /me endpoint
      # (e.g. via an explicit `authorize_as`) gets a 403 rather than a 500.
      class Action < Admin::Action
        private

        # Returns the teacher_id from the JWT claims.
        # Halts 403 if the current account has no teacher_id (e.g. a super_admin
        # who has no teacher record linked to their account).
        def require_teacher_identity!
          id = current_account&.teacher_id
          halt_forbidden if id.nil?
          id
        end

        def halt_forbidden
          halt 403, { error: "forbidden" }.to_json
        end
      end
    end
  end
end
