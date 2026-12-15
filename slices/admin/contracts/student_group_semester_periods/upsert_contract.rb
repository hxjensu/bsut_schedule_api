# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroupSemesterPeriods
      class UpsertContract < Dry::Validation::Contract
        params do
          required(:period).hash do
            required(:period_kind).value(included_in?: %w[semester lecture_week credit_week exam_session])
            required(:start_date).value(:date)
            required(:end_date).value(:date)
          end
        end

        rule(:period) do
          if value[:end_date] && value[:start_date] && value[:end_date] < value[:start_date]
            key(%i[period end_date]).failure("must not be before start_date")
          end
        end
      end
    end
  end
end
