# frozen_string_literal: true

module Admin
  module Repos
    class SpecialityRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        speciality_id = Integer(id)

        transaction do
          speciality = specialities.dataset.where(id: speciality_id).for_update.first
          next({ status: :missing }) unless speciality

          groups_count = specialities.dataset.db[:student_groups].where(speciality_id:).count
          next({ status: :blocked, speciality:, dependencies: { student_groups: groups_count } }) if groups_count.positive?

          deleted = specialities.dataset.where(id: speciality_id).delete
          deleted.positive? ? { status: :deleted, speciality: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def by_faculty(faculty_id)
        aggregate.where(faculty_id: faculty_id).to_a
      end

      def find_by_id(id)
        specialities.by_pk(id).one
      end

      private

      def aggregate
        specialities.combine(:faculty)
      end
    end
  end
end
