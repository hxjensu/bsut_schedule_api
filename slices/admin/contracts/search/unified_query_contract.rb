# frozen_string_literal: true

module Admin
  module Contracts
    module Search
      class UnifiedQueryContract < Dry::Validation::Contract
        VALID_TYPES = %w[disciplines kafedras teachers].freeze

        params do
          required(:q).filled(:string)
          optional(:types).array(:string)
        end

        rule(:q) do
          key.failure("must be at least 3 characters") if value.length < 3
        end

        rule(:types) do
          next unless key?
          invalid = value - VALID_TYPES
          key.failure("invalid types: #{invalid.join(', ')}") if invalid.any?
        end
      end
    end
  end
end
