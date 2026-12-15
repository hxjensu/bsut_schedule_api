# frozen_string_literal: true

module Admin
  module Repos
    class StudentGroupSemesterPeriodRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def for_group_semester(student_group_semester_id)
        student_group_semester_periods
          .where(student_group_semester_id: student_group_semester_id)
          .to_a
      end

      def configured?(student_group_semester_id:, period_kind:)
        student_group_semester_periods
          .where(student_group_semester_id: student_group_semester_id, period_kind: period_kind)
          .exclude(start_date: nil, end_date: nil)
          .count.positive?
      end

      # One row per (student_group_semester_id, period_kind) — POST and PATCH both
      # land here and behave identically: create on first write, update thereafter.
      def upsert(student_group_semester_id:, period_kind:, start_date:, end_date:)
        existing = student_group_semester_periods
          .where(student_group_semester_id: student_group_semester_id, period_kind: period_kind)
          .one

        if existing
          update(existing[:id], start_date: start_date, end_date: end_date)
          fetch(existing[:id])
        else
          create(
            student_group_semester_id: student_group_semester_id,
            period_kind:               period_kind,
            start_date:                start_date,
            end_date:                  end_date
          )
        end
      end
    end
  end
end
