# frozen_string_literal: true

require_relative "values/placement"

module Admin
  module Scheduling
    # Generates the bounded set of (day_of_week × time_slot × week_type) cells
    # to scan for the recommendation engine.
    #
    # Total cells: 6 days × up to 5 time_slots × up to 3 week_types = ≤90 cells.
    # Each cell becomes a Values::Placement with room_id: nil (constraints fill it in).
    class Grid
      DAYS = (1..6).to_a.freeze  # Monday=1 .. Saturday=6
      MAX_CALL_NUMBER = 5

      # @param time_slots    [Array] ROM time_slot objects with .id and .call_number
      # @param week_type_ids [Hash]  { "both"=>id, "even"=>id, "odd"=>id }
      #                     subset of week_type codes to scan (from WeekTypePolicy)
      # @param time_slots     [Array] ROM time_slot objects with .id and .call_number
      # @param week_type_ids  [Hash]  { "both"=>id, "even"=>id, "odd"=>id } (subset from WeekTypePolicy)
      # @param target_day     [Integer, nil] when set, only emit cells for this day_of_week
      # @param target_slot_id [Integer, nil] when set, only emit cells for this time_slot
      def initialize(time_slots:, week_type_ids:, target_day: nil, target_slot_id: nil)
        @time_slots      = time_slots
        @week_type_ids   = week_type_ids
        @target_day      = target_day
        @target_slot_id  = target_slot_id
      end

      # Returns candidate Placement value objects (room_id: nil).
      # When target_day/target_slot_id are set, returns only those cells (≤3 cells).
      # @return [Array<Values::Placement>]
      def cells
        days  = @target_day     ? [@target_day] : DAYS
        slots = @target_slot_id ? @time_slots.select { |s| slot_id(s) == @target_slot_id } : @time_slots

        days.flat_map do |day|
          slots.flat_map do |slot|
            @week_type_ids.map do |code, wt_id|
              Values::Placement.new(
                day_of_week:    day,
                time_slot_id:   slot_id(slot),
                call_number:    slot_call_number(slot),
                week_type_id:   wt_id,
                week_type_code: code,
                room_id:        nil
              )
            end
          end
        end
      end
      private

      def slot_id(slot)
        slot.respond_to?(:id) ? slot.id : slot[:id]
      end

      def slot_call_number(slot)
        slot.respond_to?(:call_number) ? slot.call_number : slot[:call_number]
      end
    end
  end
end
