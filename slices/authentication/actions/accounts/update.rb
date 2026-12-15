# frozen_string_literal: true

module Authentication
  module Actions
    module Accounts
      # PATCH /auth/accounts/:id — super_admin updates status/role/password/scopes.
      class Update < Authentication::AuthenticatedAction
        include Deps[update_account: "operations.accounts.update"]

        def handle(request, response)
          authorize_update!

          # Pass the authenticated actor through to the operation so its
          # self-lockout and last-super-admin safeguards apply to HTTP calls,
          # not only to direct operation invocations.
          result = update_account.call(request.params[:id], request.params.to_h, actor_id: current_account.id)

          if result.success?
            payload = result.value!
            options = payload[:initial_password] ? { params: { initial_password: payload[:initial_password] } } : {}
            render_serialized(response, Authentication::Serializers::AccountSerializer, payload[:account], options:)
          else
            render_failure(response, result.failure)
          end
        rescue Authentication::Operations::Accounts::Update::AccountSafetyError => e
          render_failure(response, e.message.to_sym)
        end

        private

        def authorize_update!
          halt_forbidden unless current_account&.super_admin?
        end
      end
    end
  end
end
