# frozen_string_literal: true

module Admin
  module Repos
    class ActivityTypeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        activity_type_period_rules: :activity_type_id,
        room_types: :activity_type_id,
        study_load_requirements: :activity_type_id
      }.freeze

      def delete_with_dependency_check(id)
        activity_type_id = Integer(id)

        transaction do
          activity_type = activity_types.dataset.where(id: activity_type_id).for_update.first
          next({ status: :missing }) unless activity_type

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = activity_types.dataset.db[table].where(column => activity_type_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, activity_type:, dependencies: }) if dependencies.any?

          deleted = activity_types.dataset.where(id: activity_type_id).delete
          deleted.positive? ? { status: :deleted, activity_type: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        activity_types.page(page).per_page(per_page).to_a
      end
    end
  end
end
