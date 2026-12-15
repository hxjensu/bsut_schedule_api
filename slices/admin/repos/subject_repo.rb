# frozen_string_literal: true

module Admin
  module Repos
    class SubjectRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk
      def all_recent(page:, per_page:)
        subjects.page(page).per_page(per_page).to_a
      end

      def search(query)
        subjects.search(query).to_a
      end

      def delete_with_dependency_check(id)
        subject_id = Integer(id)

        transaction do
          subject = subjects.dataset.where(id: subject_id).for_update.first
          next({ status: :missing }) unless subject

          streams_count = subjects.dataset.db[:curriculum_streams].where(subject_id:).count
          next({ status: :blocked, subject:, dependencies: { curriculum_streams: streams_count } }) if streams_count.positive?

          deleted = subjects.dataset.where(id: subject_id).delete
          deleted.positive? ? { status: :deleted, subject: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end
    end
  end
end
