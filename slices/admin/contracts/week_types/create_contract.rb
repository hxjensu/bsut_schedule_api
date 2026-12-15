# frozen_string_literal: true

module Admin
  module Contracts
    module WeekTypes
      class CreateContract < Dry::Validation::Contract
        params do
          required(:week_type).hash do
            required(:name).filled(:string, max_size?: 20)
            required(:code).filled(:string, max_size?: 50)
          end
        end
      end
    end
  end
end
