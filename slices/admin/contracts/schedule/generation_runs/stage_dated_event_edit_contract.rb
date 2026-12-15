# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class StageDatedEventEditContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
            required(:event_id).filled(:integer, gt?: 0)
            required(:dated_edit).hash do
              required(:revision).filled(:integer, gteq?: 0)
              required(:source_date).value(:date)
              required(:new_date).value(:date)
              required(:slot).filled(:string, max_size?: 32)
              required(:room).filled(:string, max_size?: 32)
              required(:subgroup).filled(:integer, gteq?: 0, lteq?: 2)
            end
          end
        end
      end
    end
  end
end
