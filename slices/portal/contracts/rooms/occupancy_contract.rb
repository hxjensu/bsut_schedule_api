# frozen_string_literal: true

module Portal
  module Contracts
    module Rooms
      class OccupancyContract < Dry::Validation::Contract
        params do
          required(:room_ids).array(:integer)
          required(:date).value(:string, format?: /\A\d{4}-\d{2}-\d{2}\z/)
        end

        rule(:room_ids) do
          ids = values[:room_ids]
          key.failure("must contain at least one positive room") if ids.empty? || ids.any? { |id| id <= 0 }
          key.failure("must contain at most 20 rooms") if ids.uniq.length > 20
        end
      end
    end
  end
end
