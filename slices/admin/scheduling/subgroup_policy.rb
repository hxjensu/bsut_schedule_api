# frozen_string_literal: true

module Admin
  module Scheduling
    # Determines which sub-group numbers must be scheduled for a given requirement.
    # Mirrors WeekTypePolicy: a zero-dependency PORO, fully unit-testable.
    #
    # Explicit split_strategy is authoritative when present:
    #   TOGETHER -> [0], SEPARATE -> [1, 2].
    # Legacy records without a strategy retain the lab/threshold rule:
    #   activity_type.short_name == lab_code AND students_now > threshold
    #     → schedule 2 independent sub-groups: [1, 2]
    #   otherwise
    #     → schedule the whole group: [0]
    #
    # The lab_code and threshold come from the caller (typically injected settings),
    # so this class never reads global state.
    class SubgroupPolicy
      # @param activity_short_name [String, nil]  activity_types.short_name for the requirement
      # @param students_now        [Integer, nil]  head-count from student_group_semesters
      # @param lab_code            [String]        short_name value that identifies a lab activity
      # @param threshold           [Integer]       students_now must exceed this to trigger split
      # @param split_strategy      [String, nil]  explicit TOGETHER/SEPARATE override
      # @return [Array<Integer>]  [0] = whole group; [1, 2] = two independent sub-groups
      def call(activity_short_name:, students_now:, lab_code:, threshold:, split_strategy: nil)
        case split_strategy.to_s.upcase
        when "SEPARATE" then [1, 2]
        when "TOGETHER" then [0]
        else lab?(activity_short_name, lab_code) && split?(students_now, threshold) ? [1, 2] : [0]
        end
      end

      private

      def lab?(short_name, lab_code)
        short_name.to_s.upcase == lab_code.to_s.upcase
      end

      def split?(students_now, threshold)
        students_now.to_i > threshold.to_i
      end
    end
  end
end
