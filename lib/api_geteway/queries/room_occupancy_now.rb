# frozen_string_literal: true

require "api_geteway/week_parity"

module APIGeteway
  module Queries
    # Resolves a wall-clock time → (day_of_week, week_type_id, time_slot_id) and
    # queries the schedule grid for room/group "what's happening now" features.
    #
    # @param schedule_grid  [APIGeteway::Queries::ScheduleGrid] injected
    # @param time_slots     [ROM relation or compatible] must respond to #current_slot(at)
    # @param week_types     [ROM relation or compatible] must respond to #id_by_time(at)
    class RoomOccupancyNow
      OccupancyResult = Struct.new(
        :room_id, :resolved_at, :day_of_week, :week_type_id, :week_type_name,
        :time_slot_id, :time_range, :is_occupied, :current_events,
        keyword_init: true
      )

      GroupNowResult = Struct.new(
        :group_semester_id, :resolved_at, :day_of_week, :week_type_id, :week_type_name,
        :time_slot_id, :time_range, :has_class, :current_events,
        keyword_init: true
      )

      def initialize(schedule_grid:, time_slots:, week_types:)
        @schedule_grid = schedule_grid
        @time_slots    = time_slots
        @week_types    = week_types
      end

      # Returns OccupancyResult for a room at the given time (defaults to Time.now).
      def status(room_id:, at: nil)
        at = at ? parse_time(at) : Time.now
        context = resolve_time_context(at)
        return build_vacant_room(room_id, at, context) unless context[:time_slot]

        events = schedule_grid.for_room_cell(
          room_id:      room_id,
          day_of_week:  context[:day_of_week],
          week_type_codes: context[:week_type_codes],
          time_slot_id: context[:time_slot_id]
        )
        build_room_result(room_id, at, context, events)
      end

      # Returns GroupNowResult for a group_semester at the given time (defaults to Time.now).
      def group_status(group_semester_id:, at: nil)
        at = at ? parse_time(at) : Time.now
        context = resolve_time_context(at)
        return build_no_class(group_semester_id, at, context) unless context[:time_slot]

        events = schedule_grid.for_group_cell(
          group_semester_id: group_semester_id,
          day_of_week:       context[:day_of_week],
          week_type_codes:   context[:week_type_codes],
          time_slot_id:      context[:time_slot_id]
        )
        build_group_result(group_semester_id, at, context, events)
      end

      private

      attr_reader :schedule_grid, :time_slots, :week_types

      # Resolves a Time → {day_of_week:, week_type_id:, week_type_name:, time_slot:,
      #                      time_slot_id:, time_range:}
      # Returns time_slot: nil when outside class hours.
      def resolve_time_context(at)
        day_of_week   = at.wday.zero? ? 7 : at.wday   # ISO 1=Mon..7=Sun
        week_type_row = week_types.id_by_time(at)
        time_slot     = time_slots.current_slot(at)

        {
          day_of_week:    day_of_week,
          week_type_id:   week_type_row ? week_type_row[:id] : nil,
          # Parity code + "both" — see ScheduleGrid#for_room_cell for why an exact
          # week_type_id match was wrong here.
          week_type_codes: APIGeteway::WeekParity.codes_for(at),
          week_type_name: week_type_row ? week_type_row[:name] : nil,
          time_slot:      time_slot,
          time_slot_id:   time_slot ? time_slot.id : nil,
          time_range:     time_slot ? "#{time_slot.start_time.strftime('%H:%M')} - #{time_slot.end_time.strftime('%H:%M')}" : nil
        }
      end

      # Accepts String ISO8601 or Time; returns Time.
      def parse_time(value)
        return value if value.is_a?(Time)
        Time.parse(value.to_s)
      end

      def build_vacant_room(room_id, at, ctx)
        OccupancyResult.new(
          room_id: room_id, resolved_at: at,
          day_of_week: ctx[:day_of_week], week_type_id: ctx[:week_type_id],
          week_type_name: ctx[:week_type_name], time_slot_id: ctx[:time_slot_id],
          time_range: ctx[:time_range], is_occupied: false, current_events: []
        )
      end

      def build_room_result(room_id, at, ctx, events)
        OccupancyResult.new(
          room_id: room_id, resolved_at: at,
          day_of_week: ctx[:day_of_week], week_type_id: ctx[:week_type_id],
          week_type_name: ctx[:week_type_name], time_slot_id: ctx[:time_slot_id],
          time_range: ctx[:time_range], is_occupied: events.any?,
          current_events: events
        )
      end

      def build_no_class(group_semester_id, at, ctx)
        GroupNowResult.new(
          group_semester_id: group_semester_id, resolved_at: at,
          day_of_week: ctx[:day_of_week], week_type_id: ctx[:week_type_id],
          week_type_name: ctx[:week_type_name], time_slot_id: ctx[:time_slot_id],
          time_range: ctx[:time_range], has_class: false, current_events: []
        )
      end

      def build_group_result(group_semester_id, at, ctx, events)
        GroupNowResult.new(
          group_semester_id: group_semester_id, resolved_at: at,
          day_of_week: ctx[:day_of_week], week_type_id: ctx[:week_type_id],
          week_type_name: ctx[:week_type_name], time_slot_id: ctx[:time_slot_id],
          time_range: ctx[:time_range], has_class: events.any?,
          current_events: events
        )
      end
    end
  end
end
