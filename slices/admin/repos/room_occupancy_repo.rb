# frozen_string_literal: true

require "api_geteway/queries/room_occupancy_window"

module Admin
  module Repos
    # Room occupancy for the admin ops view: schedule_events occurrences resolved
    # onto real calendar dates, room_reservations overlaid, transfers/holidays listed.
    # Delegates to APIGeteway::Queries::RoomOccupancyWindow, constructed with this
    # slice's own `schedule_events` relation — ROM relations are scoped per slice and
    # cannot be resolved globally, matching the ScheduleGrid/SchedulePresence/
    # ScheduleOccurrences precedent (see lib/api_geteway/queries/*).
    class RoomOccupancyRepo < Admin::DB::Repo
      # `anchor` is the reference date for the window (defaults to Moscow "today" —
      # the caller resolves that via APIGeteway::Calendar::Clock before calling in).
      # `date`, when given, narrows the window to that single calendar day.
      def window(room_id:, anchor:, date: nil)
        occupancy_query.call(room_id: room_id, anchor: anchor, date: date)
      end

      private

      def occupancy_query
        @occupancy_query ||= APIGeteway::Queries::RoomOccupancyWindow.new(schedule_events)
      end
    end
  end
end
