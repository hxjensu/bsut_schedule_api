# frozen_string_literal: true

module Admin
  module Repos
    class WeekTypeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      DELETE_DEPENDENCIES = {
        schedule_events: :week_type_id,
        teacher_time_constraints: :week_type_id
      }.freeze

      def delete_with_dependency_check(id)
        week_type_id = Integer(id)

        transaction do
          week_type = week_types.dataset.where(id: week_type_id).for_update.first
          next({ status: :missing }) unless week_type

          dependencies = DELETE_DEPENDENCIES.each_with_object({}) do |(table, column), counts|
            count = week_types.dataset.db[table].where(column => week_type_id).count
            counts[table] = count if count.positive?
          end
          next({ status: :blocked, week_type:, dependencies: }) if dependencies.any?

          deleted = week_types.dataset.where(id: week_type_id).delete
          deleted.positive? ? { status: :deleted, week_type: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        week_types.page(page).per_page(per_page).to_a
      end
    end
  end
end
