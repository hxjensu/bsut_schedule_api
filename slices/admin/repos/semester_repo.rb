# frozen_string_literal: true

module Admin
  module Repos
    class SemesterRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        excel_files: :semester_id,
        schedule_generation_runs: :semester_id,
        student_group_semesters: :semester_id,
        teacher_schedule_wishes: :semester_id,
        teacher_time_constraints: :semester_id
      }.freeze

      def delete_with_dependency_check(id)
        semester_id = Integer(id)

        transaction do
          semester = semesters.dataset.where(id: semester_id).for_update.first
          next({ status: :missing }) unless semester

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = semesters.dataset.db[table].where(column => semester_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, semester:, dependencies: }) if dependencies.any?

          deleted = semesters.dataset.where(id: semester_id).delete
          deleted.positive? ? { status: :deleted, semester: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        semesters.order(Sequel.desc(:start_year), Sequel.desc(:number), Sequel.desc(:id)).page(page).per_page(per_page).to_a
      end

      def for_teacher(teacher_id)
        ids = semesters.dataset.naked
          .join(:student_group_semesters, { semester_id: Sequel[:semesters][:id] })
          .join(:curriculum_streams, { group_semester_id: Sequel[:student_group_semesters][:id] })
          .join(:study_load_requirements, { stream_id: Sequel[:curriculum_streams][:id] })
          .join(:teaching_assignments, { load_requirement_id: Sequel[:study_load_requirements][:id] })
          .join(:teacher_on_kafedras, { id: Sequel[:teaching_assignments][:teacher_on_kafedra_id] })
          .where(Sequel[:teacher_on_kafedras][:teacher_id] => teacher_id.to_i)
          .select(Sequel[:semesters][:id])
          .distinct
          .all
          .map { |row| row[:id] }

        semesters.where(id: ids).to_a
      end

      def find_by(start_year:, end_year:, number:)
        semesters.where(start_year: start_year, end_year: end_year, number: number).one
      end

      def find_or_create(start_year:, end_year:, number:)
        existing = find_by(start_year: start_year, end_year: end_year, number: number)
        return existing if existing

        create(start_year: start_year, end_year: end_year, number: number)
      end
    end
  end
end
