# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class CreateContract < Dry::Validation::Contract
        params do
          required(:faculty).hash do
            required(:name).filled(:string)
            required(:short_name).filled(:string)
          end
        end
      end
    end
  end
end
