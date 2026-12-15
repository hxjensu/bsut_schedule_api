# frozen_string_literal: true

module Authentication
  module Contracts
    # Shared password strength rule for every contract that accepts a caller-supplied
    # password (initial account creation, account update, self-service change). An
    # 8-character length floor alone lets a purely numeric or purely alphabetic string
    # through — this adds a minimal complexity floor for admin/scheduler accounts
    # holding real scope (security review 2026-07-12 §3.7). Auto-generated initial
    # passwords (SecureRandom.urlsafe_base64) never go through this — they're never
    # weak by construction.
    module PasswordPolicy
      FAILURE_MESSAGE = "must contain at least one letter and one digit"

      def self.weak?(password)
        !(password =~ /[[:alpha:]]/ && password =~ /[[:digit:]]/)
      end
    end
  end
end
