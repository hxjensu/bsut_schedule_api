# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroupSemesters
      class ScheduleContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          optional(:date).value(:date)
          # Calendar period whose own timetable to return. "semester" (or absent)
          # means the ordinary parity grid; the others each have a week_types code
          # of the same name.
          optional(:period).value(included_in?: %w[semester lecture_week credit_week exam_session])
        end
      end
    end
  end
end
