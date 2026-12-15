# frozen_string_literal: true

module Authentication
  module Actions
    module Passwords
      # POST /auth/password — change the authenticated account's own password.
      #
      # This endpoint is always reachable even when must_change_password is true
      # (the gate is explicitly skipped). On success it returns a fresh token pair
      # so the caller can continue without re-logging in.
      class Update < Authentication::AuthenticatedAction
        # Allow accounts with must_change_password: true to reach this endpoint.
        skip_password_change_gate!

        include Deps[
          update_password:     "operations.passwords.update",
          validation_contract: "contracts.passwords.update_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          result = update_password.call(
            account_id: current_account.id,
            params:     request.params.to_h
          )

          if result.success?
            render_json(response, result.value!, status: 200)
          else
            render_failure(response, result.failure)
          end
        end
      end
    end
  end
end
