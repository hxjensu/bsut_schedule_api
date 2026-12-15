# frozen_string_literal: true

module Admin
  module Repos
    class AcademicTitleRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        academic_title_id = Integer(id)

        transaction do
          academic_title = academic_titles.dataset.where(id: academic_title_id).for_update.first
          next({ status: :missing }) unless academic_title

          teachers_count = academic_titles.dataset.db[:teachers].where(academic_title_id:).count
          next({ status: :blocked, academic_title:, dependencies: { teachers: teachers_count } }) if teachers_count.positive?

          deleted = academic_titles.dataset.where(id: academic_title_id).delete
          deleted.positive? ? { status: :deleted, academic_title: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        academic_titles.page(page).per_page(per_page).to_a
      end
    end
  end
end
