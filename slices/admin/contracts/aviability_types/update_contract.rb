# frozen_string_literal: true

module Admin
  module Contracts
    module AviabilityTypes
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:aviability_type).hash do
            optional(:name).filled(:string)
          end
        end
      end
    end
  end
end
