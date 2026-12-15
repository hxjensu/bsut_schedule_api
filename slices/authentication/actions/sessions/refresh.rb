# frozen_string_literal: true

module Authentication
  module Actions
    module Sessions
      # POST /auth/sessions/refresh — exchange a refresh token for a new token pair.
      class Refresh < Authentication::Action
        include Deps[refresh_tokens: "operations.refresh_tokens"]

        def handle(request, response)
          result = refresh_tokens.call(request.params[:refresh_token])

          if result.success?
            render_json(response, result.value!)
          else
            render_failure(response, result.failure)
          end
        end
      end
    end
  end
end
