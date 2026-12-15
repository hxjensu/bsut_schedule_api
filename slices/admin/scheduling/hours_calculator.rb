# frozen_string_literal: true

module Admin
  module Scheduling
    class HoursCalculator
      CREDITED_WEEK_TYPES = %w[both even odd].freeze

      # @param hours_per_event [Integer] from study_load_requirements.hours_per_event
      # @param hours_assigned  [Integer] from study_load_requirements.hours_assigned (nil -> 0)
      # @param breakdown       [Hash]    { "both"=>n, "even"=>n, "odd"=>n } (missing keys = 0)
      # @return [Hash]         { actual_hours: Integer, control_sum: Integer }
      def call(hours_per_event:, hours_assigned:, breakdown:)
        both_count       = breakdown.fetch("both", 0)
        alternating_count = breakdown.fetch("even", 0) + breakdown.fetch("odd", 0)

        actual_hours = both_count * hours_per_event +
                       alternating_count * (hours_per_event / 2)

        control_sum = (hours_assigned || 0) - actual_hours

        { actual_hours: actual_hours, control_sum: control_sum }
      end

      def control_sum_after_event(hours_per_event:, hours_assigned:, breakdown:, week_type_code:, replacing_week_type_code: nil)
        projected = breakdown.to_h.transform_keys(&:to_s).transform_values(&:to_i)
        if CREDITED_WEEK_TYPES.include?(replacing_week_type_code.to_s)
          code = replacing_week_type_code.to_s
          projected[code] = [projected.fetch(code, 0) - 1, 0].max
        end
        if CREDITED_WEEK_TYPES.include?(week_type_code.to_s)
          code = week_type_code.to_s
          projected[code] = projected.fetch(code, 0) + 1
        end

        call(hours_per_event:, hours_assigned:, breakdown: projected).fetch(:control_sum)
      end
    end
  end
end
