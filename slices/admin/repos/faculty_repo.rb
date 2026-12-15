# frozen_string_literal: true

module Admin
  module Repos
    class FacultyRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        account_scopes: :faculty_id,
        kafedras: :faculty_id,
        schedule_generation_runs: :faculty_id,
        specialities: :faculty_id
      }.freeze

      def delete_with_dependency_check(id)
        faculty_id = Integer(id)

        transaction do
          faculty = faculties.dataset.where(id: faculty_id).for_update.first
          next({ status: :missing }) unless faculty

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = faculties.dataset.db[table].where(column => faculty_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, faculty:, dependencies: }) if dependencies.any?

          deleted = faculties.dataset.where(id: faculty_id).delete
          deleted.positive? ? { status: :deleted, faculty: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        faculties.page(page).per_page(per_page).to_a
      end
    end
  end
end
