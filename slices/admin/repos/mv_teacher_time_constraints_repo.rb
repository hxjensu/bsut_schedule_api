# frozen_string_literal: true

module Admin
  module Repos
    class MvTeacherTimeConstraintsRepo < Admin::DB::Repo
      def for_teacher_and_semester(teacher_id:, semester_id:)
        mv_teacher_time_constraints.for_teacher_and_semester(teacher_id:, semester_id:).to_a
      end

      def for_semester(semester_id)
        mv_teacher_time_constraints.for_semester(semester_id).to_a
      end
    end
  end
end
