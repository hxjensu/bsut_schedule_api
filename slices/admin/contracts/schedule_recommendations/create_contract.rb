# frozen_string_literal: true

module Admin
  module Contracts
    module ScheduleRecommendations
      # Contract for POST /admin/schedule_recommendations
      # Input: group + specific time slot → recommendations for all pending requirements.
      #
      # The scheduler knows the group they are building a timetable for and the empty
      # slot they want to fill. The system resolves which requirements have remaining
      # hours and which placements are viable at that slot.
      class CreateContract < Dry::Validation::Contract
        params do
          required(:schedule_recommendation).hash do
            required(:student_group_semester_id).filled(:integer)
            required(:day_of_week).filled(:integer)
            required(:time_slot_id).filled(:integer)
            optional(:period).maybe(:string, included_in?: %w[semester lecture_week credit_week exam_session])
            # Override the global lab_split_threshold setting for this request only.
            optional(:split_threshold).maybe(:integer)
          end
        end

        rule("schedule_recommendation.day_of_week") do
          val = values.dig(:schedule_recommendation, :day_of_week).to_i
          key.failure("must be between 1 (Monday) and 6 (Saturday)") unless (1..6).cover?(val)
        end
      end
    end
  end
end
