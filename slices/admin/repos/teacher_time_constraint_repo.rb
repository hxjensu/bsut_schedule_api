# frozen_string_literal: true

module Admin
  module Repos
    class TeacherTimeConstraintRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      CELL_FIELDS = %i[teacher_id time_slot_id week_type_id day_of_week semester_id].freeze

      def for_teacher_and_semester(teacher_id:, semester_id:)
        teacher_time_constraints
          .where(teacher_id: teacher_id.to_i, semester_id: semester_id.to_i)
          .order(:time_slot_id, :day_of_week, :week_type_id)
          .to_a
      end

      def for_semester(semester_id)
        teacher_time_constraints.where(semester_id: semester_id.to_i).to_a
      end

      def find_cell(attributes)
        values = attributes.slice(*CELL_FIELDS).transform_values(&:to_i)
        teacher_time_constraints.where(values).one
      end
    end
  end
end
