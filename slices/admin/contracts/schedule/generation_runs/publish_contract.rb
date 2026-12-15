# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module GenerationRuns
        class PublishContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
            required(:generation_run).hash do
              required(:revision).filled(:integer, gteq?: 0)
              required(:accepted_keys).array(:string)
            end
          end

          rule(:generation_run) do
            key.failure("select at least one proposal row") if value[:accepted_keys].empty?
          end
        end
      end
    end
  end
end
