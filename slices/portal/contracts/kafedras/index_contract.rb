# frozen_string_literal: true

module Portal
  module Contracts
    module Kafedras
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
        end
      end
    end
  end
end
