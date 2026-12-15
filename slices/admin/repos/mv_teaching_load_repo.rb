# frozen_string_literal: true

module Admin
  module Repos
    class MvTeachingLoadRepo < Admin::DB::Repo
      def for_faculty_and_semester(faculty_id:, semester_id:)
        mv_teaching_load.for_faculty_and_semester(faculty_id:, semester_id:).to_a
      end

      def for_faculty(faculty_id)
        mv_teaching_load.for_faculty(faculty_id).to_a
      end

      def for_semester(semester_id)
        mv_teaching_load.for_semester(semester_id).to_a
      end
    end
  end
end
