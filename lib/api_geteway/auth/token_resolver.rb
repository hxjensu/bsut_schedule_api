# frozen_string_literal: true

module APIGeteway
  module Auth
    # Non-halting mixin that resolves a Bearer token into a CurrentAccount and verifies
    # its authorization claims against the current account record.
    #
    # Both TokenAuthentication (hard 401) and OptionalTokenAuthentication (lenient)
    # include this module to share the resolution logic, Thread-local storage, and
    # halt helpers — without duplicating any code.
    #
    # Thread-safety note: Puma processes exactly one request per thread. The after
    # hook `clear_current_account` MUST be registered by every consumer to prevent
    # Thread-local leakage across pooled threads.
    module TokenResolver
      # Thread-local key for the per-request current account.
      # Moved here from TokenAuthentication so both auth concerns share the same key.
      CURRENT_ACCOUNT_KEY = :api_geteway_current_account

      # Reads and verifies the Bearer token, rejects disabled/stale authorization claims,
      # and stores the current principal in Thread.current AND request.env.
      #
      # On missing, invalid, expired, disabled, or stale token → returns nil.
      def resolve_current_account(request)
        Thread.current[CURRENT_ACCOUNT_KEY] = nil
        request.env.delete("api_geteway.current_account")
        token = bearer_token(request)
        return nil if token.nil?

        claims  = token_codec.decode(token)
        return nil unless claims[:session_version].is_a?(Integer) && claims[:session_version].positive?
        account = CurrentAccount.from_claims(claims)
        stored = load_account_record(account.id)
        return nil unless stored&.active? && stored.session_version == claims[:session_version]

        current = CurrentAccount.from_claims(stored.token_claims)
        return nil unless account.authorization_fingerprint == current.authorization_fingerprint

        account = current
        Thread.current[CURRENT_ACCOUNT_KEY]          = account
        request.env["api_geteway.current_account"]   = account
        account
      rescue StandardError
        # Fail closed when the account state cannot be verified. This also makes role,
        # scope, grant and disablement changes effective immediately for access tokens.
        Thread.current[CURRENT_ACCOUNT_KEY] = nil
        request.env.delete("api_geteway.current_account")
        nil
      end

      # Returns the CurrentAccount stored in Thread.current for this request, or nil.
      def current_account
        Thread.current[CURRENT_ACCOUNT_KEY]
      end

      def load_account_record(account_id)
        Hanami.app.slices[:authentication]["repos.account_repo"].by_id(account_id)
      end

      # After-hook: clears the Thread-local slot to prevent leakage across pooled threads.
      def clear_current_account(_req, _res)
        Thread.current[CURRENT_ACCOUNT_KEY] = nil
      end

      # Extracts the raw token string from "Authorization: Bearer <token>".
      # Returns nil when the header is absent or malformed.
      def bearer_token(request)
        request.get_header("HTTP_AUTHORIZATION").to_s[/\ABearer\s+(.+)\z/, 1]
      end

      # Coarse role gate: halts 403 unless the current account's role is in +roles+.
      # Fine-grained, scope-aware checks live in the authorization policies.
      def require_role!(*roles)
        return if current_account && (roles.map(&:to_s) & current_account.roles).any?

        halt_forbidden
      end

      def halt_unauthorized
        halt 401, { error: "unauthorized" }.to_json
      end

      def halt_forbidden
        halt 403, { error: "forbidden" }.to_json
      end
    end
  end
end
