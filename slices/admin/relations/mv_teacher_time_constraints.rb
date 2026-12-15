# frozen_string_literal: true

module Admin
  module Relations
    class MvTeacherTimeConstraints < Admin::DB::Relation
      schema :mv_teacher_time_constraints, infer: true

      def for_teacher(teacher_id)
        where(teacher_id: teacher_id.to_i)
      end

      def for_semester(semester_id)
        where(semester_id: semester_id.to_i)
      end

      def for_teacher_and_semester(teacher_id:, semester_id:)
        where(teacher_id: teacher_id.to_i, semester_id: semester_id.to_i)
      end
    end
  end
end
