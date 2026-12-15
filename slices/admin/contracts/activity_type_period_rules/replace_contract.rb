# frozen_string_literal: true

module Admin
  module Contracts
    module ActivityTypePeriodRules
      class ReplaceContract < Dry::Validation::Contract
        params do
          required(:rules).array(:hash) do
            required(:activity_type_id).value(:integer, gt?: 0)
            required(:period_kind).value(included_in?: %w[lecture_week credit_week exam_session])
          end
        end

        rule(:rules) do
          values[:rules].map { |rule| [rule[:activity_type_id], rule[:period_kind]] }.then do |pairs|
            key.failure("contains duplicate activity type and period") if pairs.uniq.length != pairs.length
          end
        end
      end
    end
  end
end
