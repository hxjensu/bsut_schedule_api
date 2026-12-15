# frozen_string_literal: true

module Admin
  module Repos
    class KafedraRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        account_scopes: :kafedra_id,
        curriculum_streams: :kafedra_id,
        teacher_on_kafedras: :kafedra_id
      }.freeze

      def delete_with_dependency_check(id)
        kafedra_id = Integer(id)

        transaction do
          kafedra = kafedras.dataset.where(id: kafedra_id).for_update.first
          next({ status: :missing }) unless kafedra

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = kafedras.dataset.db[table].where(column => kafedra_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, kafedra:, dependencies: }) if dependencies.any?

          deleted = kafedras.dataset.where(id: kafedra_id).delete
          deleted.positive? ? { status: :deleted, kafedra: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def find_with_teachers(teacher_id)
        aggregate
          .join(teacher_on_kafedras, kafedra_id: :id)
          .where(teacher_on_kafedras[:teacher_id] => teacher_id)
          .to_a
      end

      def find_with_faculty(faculty_id)
        aggregate.where(faculty_id: faculty_id).to_a
      end

      def search(query, limit: 50)
        aggregate.search(query.to_s.strip).limit(limit).to_a
      end

      private

      def aggregate
        kafedras.combine(:faculty)
      end
    end
  end
end
