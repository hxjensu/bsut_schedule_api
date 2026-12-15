# frozen_string_literal: true

require "dry/monads"

module Authentication
  module Operations
    # Rotates a refresh token: validates + single-uses the presented refresh token, reloads
    # the account (so revoked/disabled accounts cannot refresh), and issues a new pair.
    class RefreshTokens
      include Dry::Monads[:result]

      include Deps[
        repo: "repos.account_repo",
        token_codec: "auth.token_codec",
        refresh_store: "auth.refresh_store"
      ]

      def call(refresh_token)
        rotated = refresh_store.rotate(refresh_token)
        return Failure(:invalid_refresh_token) unless rotated

        account_id, new_refresh, session_version = rotated
        account = repo.by_id(account_id)
        unless account&.active? && session_version.is_a?(Integer) && account.session_version == session_version
          # Rotation already created a replacement. Revoke it when its owner is
          # missing or disabled so re-enabling an account cannot revive it.
          refresh_store.revoke(new_refresh)
          return Failure(:account_not_found) unless account
          return Failure(:account_disabled) unless account.active?
          return Failure(:invalid_refresh_token)
        end

        Success(
          access_token: token_codec.encode(account.token_claims),
          refresh_token: new_refresh,
          token_type: "Bearer",
          expires_in: token_codec.ttl
        )
      end
    end
  end
end
