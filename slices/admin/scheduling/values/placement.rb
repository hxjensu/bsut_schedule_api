# frozen_string_literal: true

module Admin
  module Scheduling
    module Values
      # Represents a single candidate grid cell: a (day, slot, week_type) triple
      # plus the chosen room (if already selected by a constraint).
      Placement = Data.define(
        :day_of_week,      # Integer 1-6
        :time_slot_id,     # Integer — FK to time_slots
        :call_number,      # Integer 1-5 — position in the teaching day (for day-edge check)
        :week_type_id,     # Integer — FK to week_types
        :week_type_code,   # String "both"|"even"|"odd"
        :room_id           # Integer|nil — set by RoomAvailabilityConstraint when a free room is found
      )
    end
  end
end
