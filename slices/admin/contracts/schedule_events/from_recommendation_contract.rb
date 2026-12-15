# frozen_string_literal: true

module Admin
  module Contracts
    module ScheduleEvents
      class FromRecommendationContract < Dry::Validation::Contract
        params do
          required(:recommendation).hash do
            required(:day_of_week).filled(:integer)
            required(:time_slot_id).filled(:integer)
            required(:call_number).filled(:integer)
            required(:week_type_id).filled(:integer)
            required(:week_type_code).filled(:string)
            optional(:room_id).maybe(:integer)
            optional(:event_room_ids).array(:integer)
            required(:teacher_on_kafedra_ids).value(:array)
            required(:load_requirement_ids).value(:array)
            optional(:score).maybe(:float)
            optional(:group_semester_ids).value(:array)
            optional(:pair_event_id).maybe(:integer)
            optional(:is_day_edge).maybe(:bool)
            optional(:week_type_recommendation).maybe(:string)
            optional(:subgroup_number).maybe(:integer)
            # Present = one-off placement on that calendar date instead of a weekly recurrence.
            optional(:specific_date).maybe(:date)
          end
        end
      end
    end
  end
end
