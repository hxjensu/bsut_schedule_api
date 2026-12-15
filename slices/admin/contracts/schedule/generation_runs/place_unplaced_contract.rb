# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class PlaceUnplacedContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
            required(:requirement_key).filled(:string, max_size?: 128)
            required(:ordinal).filled(:integer, gt?: 0)
            required(:subgroup).filled(:integer, gteq?: 0)
            required(:unplaced_edit).hash do
              required(:revision).filled(:integer, gteq?: 0)
              required(:weekday).filled(:string, included_in?: %w[monday tuesday wednesday thursday friday saturday])
              required(:slot).filled(:string, max_size?: 32)
              required(:room).filled(:string, max_size?: 32)
              required(:week_type).filled(:string, included_in?: %w[both even odd])
            end
          end
        end
      end
    end
  end
end
