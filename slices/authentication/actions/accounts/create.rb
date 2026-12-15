# frozen_string_literal: true

module Authentication
  module Actions
    module Accounts
      # POST /auth/accounts — super_admin provisions a new account.
      #
      # When `password` is omitted from the request, a high-entropy initial password is
      # generated and returned ONCE in the `initial_password` field of the response.
      # The account is created with `must_change_password: true` so the gate forces a
      # password change before the new account can use any other endpoint.
      #
      # SECURITY: `initial_password` is NEVER written to logs or audit events — the
      # AuditListener receives only the account public_attributes.
      class Create < Authentication::AuthenticatedAction
        include Deps[create_account: "operations.accounts.create"]

        def handle(request, response)
          authorize_provision!

          result = create_account.call(request.params.to_h, actor_id: current_account.id)

          if result.success?
            payload = result.value!

            # Surface the generated initial_password ONCE, via serializer params (not a
            # real attribute of the resource). Never log this value.
            params = payload.key?(:initial_password) ? { initial_password: payload[:initial_password] } : {}

            render_serialized(response, Authentication::Serializers::AccountSerializer, payload[:account],
                               status: 201, options: { params: params })
          else
            render_failure(response, result.failure)
          end
        end

        private

        # Scoped department administrators may provision teacher identities only
        # inside their own department. Global administrators retain full control.
        def authorize_provision!
          halt_forbidden unless current_account&.super_admin?
        end
      end
    end
  end
end
