# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      class PairingConstraint < Constraint
        # @param max_call_number [Integer] highest call_number among all time_slots (from seeds: 5)
        def initialize(max_call_number: 5)
          @max_call_number = max_call_number
        end

        def free?(placement, context)
          return true if placement.week_type_code == "both"

          # Alternating placement: must pair or be at a day edge
          paired?(placement, context) || day_edge?(placement)
        end

        def score(placement, context)
          return 1.0 if placement.week_type_code == "both"

          paired?(placement, context) ? 1.0 : 0.7
        end

        private

        OPPOSITE = { "even" => "odd", "odd" => "even" }.freeze

        def paired?(placement, context)
          opposite = OPPOSITE[placement.week_type_code]
          return false unless opposite

          context.existing_events.any? do |ev|
            ev[:day_of_week]    == placement.day_of_week &&
              ev[:time_slot_id] == placement.time_slot_id &&
              ev[:week_type_code] == opposite
          end
        end

        def day_edge?(placement)
          placement.call_number == 1 || placement.call_number == @max_call_number
        end
      end
    end
  end
end
