# frozen_string_literal: true

module Authentication
  module Actions
    module Sessions
      # DELETE /auth/sessions — logout. Revokes the supplied refresh token (idempotent).
      class Destroy < Authentication::Action
        include Deps[revoke_tokens: "operations.revoke_tokens"]

        def handle(request, response)
          result = revoke_tokens.call(request.params[:refresh_token])
          response.status = 204
        end
      end
    end
  end
end
