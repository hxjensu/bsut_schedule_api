# frozen_string_literal: true

module Authentication
  module Contracts
    module Passwords
      # Validates the payload for POST /auth/password.
      # Requires both the current password (for re-authentication) and the new password.
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:current_password).filled(:string)
          required(:new_password).filled(:string, min_size?: 8)
        end

        rule(:new_password, :current_password) do
          if values[:new_password] == values[:current_password]
            key(:new_password).failure("must differ from the current password")
          end
        end

        rule(:new_password) do
          key.failure(PasswordPolicy::FAILURE_MESSAGE) if PasswordPolicy.weak?(value)
        end
      end
    end
  end
end
