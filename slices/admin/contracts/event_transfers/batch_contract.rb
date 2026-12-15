# frozen_string_literal: true

module Admin
  module Contracts
    module EventTransfers
      class BatchContract < Dry::Validation::Contract
        params do
          required(:batch).hash do
            required(:moves).array(:hash) do
              required(:event_id).value(:integer, gt?: 0)
              required(:source_date).value(:date)
              required(:target_date).value(:date)
            end
            optional(:reason).maybe(:string)
          end
        end

        rule(:batch) do
          moves = value[:moves]
          key(%i[batch moves]).failure("must contain 1 to 30 occurrences") unless moves.size.between?(1, 30)
          sources = moves.map { |move| [move[:event_id], move[:source_date]] }
          key(%i[batch moves]).failure("contains a repeated occurrence") unless sources.uniq.size == sources.size
          key(%i[batch moves]).failure("source and target dates must differ") if moves.any? { |move| move[:source_date] == move[:target_date] }
        end
      end
    end
  end
end
