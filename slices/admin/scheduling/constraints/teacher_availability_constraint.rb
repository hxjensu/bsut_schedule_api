# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      class TeacherAvailabilityConstraint < Constraint
        def initialize(teachers_relation:)
          @teachers = teachers_relation
        end

        def free?(placement, context)
          context.teacher_on_kafedra_ids.none? do |tok_id|
            @teachers.has_occupied?(
              teacher_on_kafedra_id: tok_id,
              week_type_id:          placement.week_type_id,
              day_of_week:           placement.day_of_week,
              time_slot_id:          placement.time_slot_id,
              semester_id:           context.semester_id
            )
          end
        end

        def score(placement, context)
          1.0
        end
      end
    end
  end
end
