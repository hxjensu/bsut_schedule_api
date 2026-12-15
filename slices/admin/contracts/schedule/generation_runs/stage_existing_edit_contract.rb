# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class StageExistingEditContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
            required(:event_id).filled(:integer, gt?: 0)
            required(:existing_edit).hash do
              required(:revision).filled(:integer, gteq?: 0)
              required(:weekday).filled(:string, included_in?: %w[monday tuesday wednesday thursday friday saturday])
              required(:slot).filled(:string, max_size?: 32)
              required(:room).filled(:string, max_size?: 32)
              required(:week_type).filled(:string, included_in?: %w[both even odd])
              required(:subgroup).filled(:integer, included_in?: [0, 1, 2])
            end
          end
        end
      end
    end
  end
end
