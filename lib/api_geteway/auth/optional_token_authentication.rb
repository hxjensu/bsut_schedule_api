# frozen_string_literal: true

require_relative "token_resolver"

module APIGeteway
  module Auth
    # Lenient auth mixin for the public portal slice.
    #
    # A request without a Bearer token, or with an expired/invalid token, is treated
    # as anonymous — the action proceeds normally and `current_account` returns nil.
    # A request carrying a valid token is enriched: `current_account` returns the
    # decoded account for the duration of the request.
    #
    # The `after :clear_current_account` hook is mandatory: it prevents Thread-local
    # leakage across Puma's pooled threads when a request is served by a thread that
    # previously held an authenticated account.
    module OptionalTokenAuthentication
      def self.included(base)
        base.before :authenticate_optional!
        base.after  :clear_current_account
      end

      include TokenResolver

      private

      # Never halts. Resolves to a CurrentAccount on valid token, nil otherwise.
      def authenticate_optional!(request, _response)
        resolve_current_account(request)
      end
    end
  end
end
