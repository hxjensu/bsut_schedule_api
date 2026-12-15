# frozen_string_literal: true

module Admin
  module Contracts
    module Buildings
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:building).hash do
            optional(:building_type_id).value(:integer)
            optional(:number).maybe(:integer)
          end
        end
      end
    end
  end
end
