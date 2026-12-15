# frozen_string_literal: true

require "dry/monads"

module Authentication
  module Operations
    # Mints an access (JWT) + refresh (opaque, Redis) token pair for an authenticated account.
    class IssueTokens
      include Dry::Monads[:result]

      include Deps[
        token_codec: "auth.token_codec",
        refresh_store: "auth.refresh_store"
      ]

      def call(account)
        access = token_codec.encode(account.token_claims)
        refresh = refresh_store.issue(account.id, session_version: account.session_version)

        Success(
          access_token: access,
          refresh_token: refresh,
          token_type: "Bearer",
          expires_in: token_codec.ttl
        )
      end
    end
  end
end
