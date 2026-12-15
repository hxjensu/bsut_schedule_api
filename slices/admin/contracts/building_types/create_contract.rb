# frozen_string_literal: true

module Admin
  module Contracts
    module BuildingTypes
      class CreateContract < Dry::Validation::Contract
        params do
          required(:building_type).hash do
            required(:name).filled(:string, max_size?: 30)
            required(:short_name).filled(:string, max_size?: 30)
          end
        end
      end
    end
  end
end
