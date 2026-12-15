# frozen_string_literal: true

module Portal
  module Repos
    class StudentGroupRepo < Portal::DB::Repo
      def studying_groups_for_faculty(faculty_id:, semester_id:)
        APIGeteway::Queries::StudyingGroups.new(student_groups).for_faculty(
          faculty_id: faculty_id, semester_id: semester_id,
          group_semester_ids: schedule_presence.group_semester_ids
        )
      end

      # Date-resolved replacement for #studying_groups_for_faculty: groups whose
      # OWN 'semester' period covers `date`, restricted to schedule-present
      # group-semesters (delegates entirely to SemesterResolver#active_for_faculty).
      def active_for_faculty(faculty_id:, date:)
        semester_resolver.active_for_faculty(faculty_id: faculty_id, date: date)
      end

      private

      def semester_resolver
        @semester_resolver ||= APIGeteway::Queries::SemesterResolver.new(schedule_events)
      end
    end
  end
end
