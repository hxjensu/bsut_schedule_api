# frozen_string_literal: true

module Portal
  module Repos
    class ScheduleEventRepo < Portal::DB::Repo
      def for_faculty_in_semester(faculty_id:, semester_id:)
        schedule_grid.for_faculty_in_semester(faculty_id: faculty_id, semester_id: semester_id)
      end

      def for_kafedra_in_semester(kafedra_id:, semester_id:)
        schedule_grid.for_kafedra_in_semester(kafedra_id: kafedra_id, semester_id: semester_id)
      end

      def for_teacher_in_semester(teacher_id:, semester_id:)
        schedule_grid.for_teacher_in_semester(teacher_id: teacher_id, semester_id: semester_id)
      end

      def for_group_semester(group_semester_id:)
        schedule_grid.for_group_semester(group_semester_id: group_semester_id)
      end

      def for_room_in_semester(room_id:, semester_id:)
        schedule_grid.for_room_in_semester(room_id: room_id, semester_id: semester_id)
      end

      private

      def schedule_grid
        @schedule_grid ||= APIGeteway::Queries::ScheduleGrid.new(schedule_events)
      end
    end
  end
end
