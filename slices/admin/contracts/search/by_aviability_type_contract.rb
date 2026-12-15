# frozen_string_literal: true

module Admin
  module Contracts
    module Search
      class ByAviabilityTypeContract < Dry::Validation::Contract
        params do
          required(:aviability_type_id).filled(:integer)
          optional(:number).hash do
            optional(:eq).filled(:integer)
            optional(:gte).filled(:integer)
            optional(:lte).filled(:integer)
          end
        end
      end
    end
  end
end
