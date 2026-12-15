# frozen_string_literal: true

module Portal
  module Contracts
    module Teachers
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:q).value(:string, min_size?: 2)
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
        end
      end
    end
  end
end
