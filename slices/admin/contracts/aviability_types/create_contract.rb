# frozen_string_literal: true

module Admin
  module Contracts
    module AviabilityTypes
      class CreateContract < Dry::Validation::Contract
        params do
          required(:aviability_type).hash do
            required(:name).filled(:string)
          end
        end
      end
    end
  end
end
