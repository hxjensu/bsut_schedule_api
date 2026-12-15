# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class ShowContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i)
          end
        end
      end
    end
  end
end
