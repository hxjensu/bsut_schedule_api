# frozen_string_literal: true

module Admin
  module Repos
    class StudentGroupSemesterRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        group_semester_id = Integer(id)

        transaction do
          group_semester = student_group_semesters.dataset.where(id: group_semester_id).for_update.first
          next({ status: :missing }) unless group_semester

          dependencies = {
            curriculum_streams: student_group_semesters.dataset.db[:curriculum_streams]
              .where(group_semester_id:).count,
            student_group_semester_periods: student_group_semesters.dataset.db[:student_group_semester_periods]
              .where(student_group_semester_id: group_semester_id).count
          }.reject { |_table, count| count.zero? }
          next({ status: :blocked, group_semester:, dependencies: }) if dependencies.any?

          deleted = student_group_semesters.dataset.where(id: group_semester_id).delete
          deleted.positive? ? { status: :deleted, group_semester: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        with_combined.page(page).per_page(per_page).to_a
      end

      def find_by_group(group_id)
        with_combined.where(group_id: group_id).to_a
      end

      def find_by_id(id)
        student_group_semesters.by_pk(id).one
      end

      # Batched lookup with the same association graph as ComposeView's own
      # student_group_semester so callers (e.g. stream-sibling labeling) can
      # reuse Serializers::Load::Presenter.group_semester on the result.
      def find_with_group_by_ids(ids)
        return [] if ids.empty?

        student_group_semesters
          .combine(:semester, student_group: [:speciality])
          .where(id: ids)
          .to_a
      end

      def find_or_create_for_group(group_id:, semester_id:, students_now:, duration:)
        existing = student_group_semesters
          .where(group_id: group_id, semester_id: semester_id)
          .one
        return existing if existing

        create(group_id: group_id, semester_id: semester_id,
               students_now: students_now, duration: duration)
      end

      private

      def with_combined
        student_group_semesters.combine(
          *paths_to_combine(Admin::Presenters::StudentGroupSemesterPresenter.combine_graph)
        )
      end

      alias aggregate with_combined
    end
  end
end
