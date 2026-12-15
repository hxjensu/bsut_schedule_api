# frozen_string_literal: true

module Admin
  module Structs
    # Entity struct for schedule_events rows.
    # Carries presentation predicates so callers don't inline status-string comparisons.
    class ScheduleEvent < Admin::DB::Struct
      def scheduled? = status == "scheduled"
      def cancelled? = status == "cancelled"
      def modified?  = status == "modified"

      # True when this event is for a specific sub-group (lab split).
      # subgroup_number is nil for whole-group events.
      def subgroup? = !subgroup_number.nil? && subgroup_number.positive?

      # Human-readable subgroup label, e.g. "Подгруппа 1".
      def subgroup_label
        subgroup? ? "Подгруппа #{subgroup_number}" : nil
      end

      # jsonapi-serializer's has_many :event_teachers builds relationship linkage
      # by calling event_teacher_ids. ROM structs don't synthesize *_ids readers
      # automatically — this explicit reader fills that gap.
      def event_teacher_ids
        return [] unless attributes.key?(:event_teachers)

        event_teachers.map(&:id)
      end
    end
  end
end
