# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class SearchContract < Dry::Validation::Contract
        params do
          required(:query).filled(:string, min_size?: 3)
        end
      end
    end
  end
end
