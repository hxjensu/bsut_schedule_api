# frozen_string_literal: true

module Admin
  module Repos
    class AcademicDegreeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        academic_degree_id = Integer(id)

        transaction do
          academic_degree = academic_degrees.dataset.where(id: academic_degree_id).for_update.first
          next({ status: :missing }) unless academic_degree

          teachers_count = academic_degrees.dataset.db[:teachers].where(academic_degree_id:).count
          next({ status: :blocked, academic_degree:, dependencies: { teachers: teachers_count } }) if teachers_count.positive?

          deleted = academic_degrees.dataset.where(id: academic_degree_id).delete
          deleted.positive? ? { status: :deleted, academic_degree: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        academic_degrees.page(page).per_page(per_page).to_a
      end
    end
  end
end
