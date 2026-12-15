# frozen_string_literal: true

module Admin
  module Repos
    class BuildingRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        building_id = Integer(id)

        transaction do
          building = buildings.dataset.where(id: building_id).for_update.first
          next({ status: :missing }) unless building

          dependencies = {
            rooms: buildings.dataset.db[:rooms].where(building_id:).count,
            map_buildings: buildings.dataset.db[:map_buildings].where(building_id:).count
          }.reject { |_table, count| count.zero? }
          next({ status: :blocked, building:, dependencies: }) if dependencies.any?

          deleted = buildings.dataset.where(id: building_id).delete
          deleted.positive? ? { status: :deleted, building: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      private

      def aggregate
        buildings.combine(:building_type)
      end
    end
  end
end
