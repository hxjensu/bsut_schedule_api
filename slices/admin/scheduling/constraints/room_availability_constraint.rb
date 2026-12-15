# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      class RoomAvailabilityConstraint < Constraint
        def initialize(rooms_relation:, week_type_code_by_id:)
          @rooms = rooms_relation
          @week_type_code_by_id = week_type_code_by_id
        end

        def free?(placement, context)
          !select_room(placement, context).nil?
        end

        def score(placement, context)
          # Prefer first-priority room (list is already priority_level ASC)
          # Give full score regardless — room availability is binary at this level
          1.0
        end

        # Returns the candidate_room_id that is free, or nil.
        # Called by PlacementStrategy after free? returns true.
        def select_room(placement, context)
        context.candidate_room_ids.find do |room_id|
          capacity = context.room_capacities[room_id]
          next false if capacity && capacity.to_i < context.required_capacity.to_i
          week_type_code = @week_type_code_by_id[placement.week_type_id]
          next false if context.reserved_room_slots.include?(
            [room_id.to_i, placement.day_of_week.to_i, placement.time_slot_id.to_i, week_type_code.to_s]
          )

          !@rooms.has_occupied?(
              room_id:      room_id,
              week_type_id: placement.week_type_id,
              day_of_week:  placement.day_of_week,
              time_slot_id: placement.time_slot_id,
              semester_id:  context.semester_id
            )
          end
        end
      end
    end
  end
end
