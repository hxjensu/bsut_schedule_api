# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      class GroupAvailabilityConstraint < Constraint
        def initialize(student_groups_relation:)
          @student_groups = student_groups_relation
        end

        def free?(placement, context)
          # Pass the actual subgroup being scheduled so that:
          #   subgroup_number == 0  → whole-group conflicts with everything (target_subgroup: 0)
          #   subgroup_number == 1  → conflicts with whole-group (0) and sub-group 1, not sub-group 2
          #   subgroup_number == 2  → conflicts with whole-group (0) and sub-group 2, not sub-group 1
          context.sibling_group_ids.none? do |group_id|
            @student_groups.has_occupied?(
              group_id:        group_id,
              week_type_id:    placement.week_type_id,
              day_of_week:     placement.day_of_week,
              time_slot_id:    placement.time_slot_id,
              target_subgroup: context.subgroup_number,
              semester_id:     context.semester_id
            )
          end
        end
      end
    end
  end
end
