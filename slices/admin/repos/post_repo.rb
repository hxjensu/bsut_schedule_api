# frozen_string_literal: true

module Admin
  module Repos
    class PostRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        post_id = Integer(id)

        transaction do
          post = posts.dataset.where(id: post_id).for_update.first
          next({ status: :missing }) unless post

          teachers_count = posts.dataset.db[:teachers].where(post_id:).count
          next({ status: :blocked, post:, dependencies: { teachers: teachers_count } }) if teachers_count.positive?

          deleted = posts.dataset.where(id: post_id).delete
          deleted.positive? ? { status: :deleted, post: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        posts.page(page).per_page(per_page).to_a
      end
    end
  end
end
