# frozen_string_literal: true

require "dry/monads"

module Authentication
  module Operations
    # Logout: revokes the presented refresh token. Idempotent — revoking an unknown token
    # still succeeds so logout never leaks whether a token was valid.
    class RevokeTokens
      include Dry::Monads[:result]

      include Deps[refresh_store: "auth.refresh_store"]

      def call(refresh_token)
        refresh_store.revoke(refresh_token)
        Success(:revoked)
      end
    end
  end
end
