# frozen_string_literal: true

module Admin
  module Contracts
    module WeekTypes
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:week_type).hash do
            optional(:name).filled(:string, max_size?: 20)
            optional(:code).filled(:string, max_size?: 50)
          end
        end
      end
    end
  end
end
