# frozen_string_literal: true

module Portal
  module Contracts
    module Rooms
      class IndexContract < Dry::Validation::Contract
        params do
          # Mirrors Portal::Contracts::Teachers::IndexContract: same param name
          # and same 2-character minimum, so both public search endpoints behave
          # identically for a caller.
          optional(:q).value(:string, min_size?: 2)
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
        end
      end
    end
  end
end
