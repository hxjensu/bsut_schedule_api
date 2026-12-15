# frozen_string_literal: true

module Admin
  module Scheduling
    module Values
      # Rich value object returned by RecommendPlacementsForSlot.
      # Groups placement candidates for one (study_load_requirement, subgroup_number) pair
      # together with all display metadata the admin grid needs.
      #
      # The placements array contains Values::Recommendation objects sorted score DESC.
      # Each placement carries the full accept payload for POST /admin/schedule_events/from_recommendation.
      # room_info is a Hash { room_id => { name:, number: } } shared across placements in this group.
      SlotRecommendationGroup = Data.define(
        :requirement,      # ROM study_load_requirement (has .id, .hours_per_event, .hours_assigned,
                           #   .activity_type, .curriculum_stream → .subject)
        :actual_hours,     # Integer — hours already placed, scoped to this subgroup
        :control_sum,      # Integer — remaining hours (negative = over-scheduled)
        :requires_split,   # Boolean — true when the lab group exceeds the split threshold
        :subgroup_number,  # Integer — 0=whole group, 1 or 2 for split sub-groups
        :teachers,         # Array<TeachingAssignment ROM obj combined with teacher_on_kafedra → teacher>
        :room_info,        # Hash { room_id => { name: String, number: String } }
        :placements        # Array<Values::Recommendation> sorted by score DESC
      )
    end
  end
end
