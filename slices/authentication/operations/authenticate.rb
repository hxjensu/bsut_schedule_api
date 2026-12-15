# frozen_string_literal: true

require "bcrypt"
require "dry/monads"

module Authentication
  module Operations
    # Verifies email + password. Returns the account (with scopes) on success, or a vague
    # Failure on any credential problem to avoid account enumeration.
    class Authenticate
      include Dry::Monads[:result]

      include Deps[
        repo: "repos.account_repo",
        contract: "contracts.sessions.create_contract"
      ]

      # Precomputed so an unknown-email request pays the same bcrypt comparison cost as a
      # known-email request, closing the timing side-channel that would otherwise let an
      # attacker distinguish "no such account" from "wrong password" by response latency.
      DUMMY_DIGEST = BCrypt::Password.create("dummy-password").freeze

      def call(params)
        validation = contract.call(params)
        return Failure(validation.errors.to_h) if validation.failure?

        account = repo.find_by_email(validation[:email].strip)
        unless account
          BCrypt::Password.new(DUMMY_DIGEST) == validation[:password]
          return Failure(:invalid_credentials)
        end
        return Failure(:account_disabled) unless account.active?
        return Failure(:invalid_credentials) unless account.password_matches?(validation[:password])

        Success(account)
      end
    end
  end
end
