# frozen_string_literal: true

module Admin
  module Contracts
    module Buildings
      class CreateContract < Dry::Validation::Contract
        params do
          required(:building).hash do
            required(:building_type_id).value(:integer)
            optional(:number).maybe(:integer)
          end
        end
      end
    end
  end
end
