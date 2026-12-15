# frozen_string_literal: true

require_relative "token_resolver"

module APIGeteway
  module Auth
    # Mixin that turns Bearer-token verification into a `before` hook. Any Action base that
    # includes this (and injects `auth.token_codec`) gains request authentication: a valid
    # JWT populates `current_account`, anything else halts with 401.
    #
    # Implementation detail: TokenResolver verifies current account state; this module
    # wires the strict (halting) authenticate! callback.
    module TokenAuthentication
      # Re-export the key constant so any existing code that references
      # TokenAuthentication::CURRENT_ACCOUNT_KEY continues to work unchanged.
      CURRENT_ACCOUNT_KEY = TokenResolver::CURRENT_ACCOUNT_KEY

      def self.included(base)
        base.before :authenticate!
        base.after  :clear_current_account
      end

      include TokenResolver

      private

      def authenticate!(request, _response)
        account = resolve_current_account(request)
        halt_unauthorized if account.nil?
      end
    end
  end
end
