# frozen_string_literal: true

require "api_geteway/queries/teacher_notice"

module Admin
  module Repos
    # Wraps APIGeteway::Queries::TeacherNotice with this slice's own
    # `schedule_events` relation — ROM relations are scoped per slice and cannot be
    # resolved globally, matching the RoomOccupancyRepo precedent.
    class TeacherNoticeRepo < Admin::DB::Repo
      def call(teacher_id:, semester_id:, period_kind:)
        notice_query.call(teacher_id: teacher_id, semester_id: semester_id, period_kind: period_kind)
      end

      private

      def notice_query
        @notice_query ||= APIGeteway::Queries::TeacherNotice.new(schedule_events)
      end
    end
  end
end
