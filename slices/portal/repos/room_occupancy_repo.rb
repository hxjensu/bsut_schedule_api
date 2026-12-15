# frozen_string_literal: true

module Portal
  module Repos
    class RoomOccupancyRepo < Portal::DB::Repo
      def status(room_id:, at: nil)
        occupancy_query.status(room_id: room_id, at: at)
      end

      def group_status(group_semester_id:, at: nil)
        occupancy_query.group_status(group_semester_id: group_semester_id, at: at)
      end

      private

      def occupancy_query
        @occupancy_query ||= APIGeteway::Queries::RoomOccupancyNow.new(
          schedule_grid: APIGeteway::Queries::ScheduleGrid.new(schedule_events),
          time_slots:    time_slots,
          week_types:    week_types
        )
      end
    end
  end
end
