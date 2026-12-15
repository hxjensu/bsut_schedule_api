# frozen_string_literal: true

module Admin
  module Contracts
    module BuildingTypes
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:building_type).hash do
            optional(:name).filled(:string, max_size?: 30)
            optional(:short_name).filled(:string, max_size?: 30)
          end
        end
      end
    end
  end
end
