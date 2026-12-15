# frozen_string_literal: true

module Admin
  module Contracts
    module ActivityTypes
      class CreateContract < Dry::Validation::Contract
        params do
          required(:activity_type).hash do
            required(:name).filled(:string, max_size?: 30)
            optional(:short_name).maybe(:string, max_size?: 10)
          end
        end
      end
    end
  end
end
