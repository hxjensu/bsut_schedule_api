# frozen_string_literal: true

module Admin
  module Scheduling
    module Values
      # One ranked viable placement returned to the client.
      # The `accept_payload` is ready to POST to /admin/schedule_events/from_recommendation.
      Recommendation = Data.define(
        :score,            # Float — higher is better
        :day_of_week,      # Integer 1-6
        :time_slot_id,     # Integer
        :call_number,      # Integer 1-5
        :week_type_id,     # Integer
        :week_type_code,   # String "both"|"even"|"odd"
        :event_room_ids,   # Array<Integer> — additional rooms, empty for engine placements
        :room_id,          # Integer — the recommended room
        :teacher_on_kafedra_ids,  # Array<Integer>
        :group_semester_ids,      # Array<Integer> — primary + sibling group_semester_ids
        :load_requirement_ids,    # Array<Integer> — primary + sibling requirement IDs for the same subject+type
        :pair_event_id,    # Integer|nil — existing event this alternating event should pair with
        :is_day_edge,      # Boolean — true if lone alternating at day edge (valid without pair)
        :week_type_recommendation, # Symbol :both | :alternating_with_pair | :alternating_lone_edge
        :subgroup_number,  # Integer — 0=whole group, 1 or 2 for split lab sub-groups
        :specific_date     # Date|nil — nil = recurring weekly; set = one-off on that date
      ) do
        # Defaulted so every existing caller (the engine builds recurring placements
        # only) keeps constructing Recommendations without naming the new member.
        def initialize(specific_date: nil, event_room_ids: [], **rest) = super
      end
    end
  end
end
