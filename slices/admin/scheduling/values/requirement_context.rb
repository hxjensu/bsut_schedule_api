# frozen_string_literal: true

module Admin
  module Scheduling
    module Values
      # All derived context for a study_load_requirement needed by the engine.
      # Built once per recommendation request; read-only after construction.
      RequirementContext = Data.define(
        :requirement,           # ROM requirement object (has .hours_per_event, .hours_assigned, .stream_id, .activity_type_id)
        :semester_id,           # Integer
        :stream,                # ROM curriculum_stream object (has .kafedra_id, .subject_id, .group_semester_id)
        :sibling_group_ids,     # Array<Integer> — student_groups.id for all stream-sibling groups (incl. primary)
        :teacher_on_kafedra_ids, # Array<Integer> — all tok IDs assigned to this requirement
        :teacher_ids,           # Array<Integer> — corresponding teachers.id (for time-window constraint)
        :candidate_room_ids,    # Array<Integer> — rooms from assignment_room_references (priority_level ASC)
        :room_capacities,       # Hash<Integer, Integer | nil> — known capacity for candidate rooms
        :reserved_room_slots,   # Set<[room_id, weekday, time_slot_id, week_type_code]>
        :required_capacity,     # Integer — students across the primary and sibling groups
        :remaining_hours,       # Integer — hours_assigned - actual_hours (subgroup-scoped); engine guards > 0
        :existing_events,       # Array of hashes { day_of_week:, time_slot_id:, week_type_code:, load_requirement_id: }
                                # — events already placed for this subgroup (for pairing logic)
        :ttc_rows,              # Array — authoritative teacher_time_constraints rows for assigned teachers
        :sibling_group_semester_ids_for_context, # Array<Integer> — all group_semester_ids (primary + siblings)
        :load_requirement_ids_for_context,       # Array<Integer> — primary + sibling requirement IDs
        :subgroup_number        # Integer — 0=whole group, 1 or 2 for split lab sub-groups
      )
    end
  end
end
