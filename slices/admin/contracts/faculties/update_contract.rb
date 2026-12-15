# frozen_string_literal: true

module Admin
  module Contracts
    module Faculties
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:faculty).hash do
            optional(:name).filled(:string)
            optional(:short_name).filled(:string)
          end
        end
      end
    end
  end
end
