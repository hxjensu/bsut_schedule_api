# frozen_string_literal: true

module Admin
  module Contracts
    module ActivityTypes
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:activity_type).hash do
            optional(:name).filled(:string, max_size?: 30)
            optional(:short_name).maybe(:string, max_size?: 10)
          end
        end
      end
    end
  end
end
