# frozen_string_literal: true

module Admin
  module Contracts
    module Posts
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:post).hash do
            optional(:name).filled(:string, max_size?: 255)
            optional(:short_name).filled(:string, max_size?: 10)
          end
        end
      end
    end
  end
end
