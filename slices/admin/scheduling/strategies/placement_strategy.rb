# frozen_string_literal: true

module Admin
  module Scheduling
    module Strategies
      # Full-week placement strategy: scans the bounded grid
      # (6 days × 5 time_slots × candidate_week_types) and returns all viable
      # Placements ranked by score.
      class PlacementStrategy < RecommendationStrategy
        def initialize(grid:, constraints:, room_constraint:, scorer:)
          @grid            = grid
          @constraints     = constraints       # Array<Constraint>, ordered cheapest-first
          @room_constraint = room_constraint   # RoomAvailabilityConstraint (special role)
          @scorer          = scorer
        end

        def recommend(context)
          results = []

          @grid.cells.each do |placement|
            # Hard-gate constraints (teacher, group availability, time-window, pairing)
            next unless @constraints.all? { |c| c.free?(placement, context) }

            # Room selection
            chosen_room_id = @room_constraint.select_room(placement, context)
            next unless chosen_room_id

            final_placement = placement.with(room_id: chosen_room_id)
            score           = @scorer.call(final_placement, context, @constraints + [@room_constraint])

            results << build_recommendation(final_placement, context, score)
          end

          results.sort_by { |r| -r.score }
        end

        private

        def build_recommendation(placement, context, score)
          paired = find_pair_event(placement, context)

          Values::Recommendation.new(
            score:                    score,
            day_of_week:              placement.day_of_week,
            time_slot_id:             placement.time_slot_id,
            call_number:              placement.call_number,
            week_type_id:             placement.week_type_id,
            week_type_code:           placement.week_type_code,
            room_id:                  placement.room_id,
            teacher_on_kafedra_ids:   context.teacher_on_kafedra_ids,
            group_semester_ids:       context.sibling_group_semester_ids_for_context,
            load_requirement_ids:     context.load_requirement_ids_for_context,
            pair_event_id:            paired&.fetch(:id),
            is_day_edge:              day_edge?(placement),
            week_type_recommendation: week_type_label(placement, paired),
            subgroup_number:          context.subgroup_number
          )
        end

        def find_pair_event(placement, context)
          return nil if placement.week_type_code == "both"

          opposite = { "even" => "odd", "odd" => "even" }[placement.week_type_code]
          context.existing_events.find do |ev|
            ev[:day_of_week]    == placement.day_of_week &&
              ev[:time_slot_id]   == placement.time_slot_id &&
              ev[:week_type_code] == opposite
          end
        end

        def day_edge?(placement)
          placement.call_number == 1 || placement.call_number == @grid.class::MAX_CALL_NUMBER
        end

        def week_type_label(placement, paired)
          return :both if placement.week_type_code == "both"

          paired ? :alternating_with_pair : :alternating_lone_edge
        end
      end
    end
  end
end
