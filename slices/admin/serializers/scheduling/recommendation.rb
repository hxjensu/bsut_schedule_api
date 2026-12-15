# frozen_string_literal: true

module Admin
  module Serializers
    module Scheduling
      class Recommendation
        def call(recommendations)
          { data: recommendations.map { |r| serialize_one(r) } }.to_json
        end

        private

        def serialize_one(rec)
          {
            score:                    rec.score,
            day_of_week:              rec.day_of_week,
            time_slot_id:             rec.time_slot_id,
            call_number:              rec.call_number,
            week_type_id:             rec.week_type_id,
            week_type_code:           rec.week_type_code,
            room_id:                  rec.room_id,
            teacher_on_kafedra_ids:   rec.teacher_on_kafedra_ids,
            group_semester_ids:       rec.group_semester_ids,
            load_requirement_ids:     rec.load_requirement_ids,
            pair_event_id:            rec.pair_event_id,
            is_day_edge:              rec.is_day_edge,
            week_type_recommendation: rec.week_type_recommendation,
            subgroup_number:          rec.subgroup_number,
            specific_date:            rec.specific_date&.to_s
          }
        end
      end
    end
  end
end
