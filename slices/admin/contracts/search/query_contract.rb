# frozen_string_literal: true

module Admin
  module Contracts
    module Search
      class QueryContract < Dry::Validation::Contract
        params do
          required(:q).filled(:string)
        end

        rule(:q) do
          key.failure("must be between 3 and 120 characters") unless value.strip.length.between?(3, 120)
        end
      end
    end
  end
end
