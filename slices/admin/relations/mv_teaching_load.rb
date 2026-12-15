# frozen_string_literal: true

module Admin
  module Relations
    class MvTeachingLoad < Admin::DB::Relation
      schema :mv_teaching_load, infer: true

      def for_faculty(faculty_id)
        where(faculty_id: faculty_id.to_i)
      end

      def for_semester(semester_id)
        where(semester_id: semester_id.to_i)
      end

      def for_faculty_and_semester(faculty_id:, semester_id:)
        where(faculty_id: faculty_id.to_i, semester_id: semester_id.to_i)
      end
    end
  end
end
