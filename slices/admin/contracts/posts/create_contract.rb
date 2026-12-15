# frozen_string_literal: true

module Admin
  module Contracts
    module Posts
      class CreateContract < Dry::Validation::Contract
        params do
          required(:post).hash do
            required(:name).filled(:string, max_size?: 255)
            required(:short_name).filled(:string, max_size?: 10)
          end
        end
      end
    end
  end
end
