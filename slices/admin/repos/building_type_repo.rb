# frozen_string_literal: true

module Admin
  module Repos
    class BuildingTypeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        building_type_id = Integer(id)

        transaction do
          building_type = building_types.dataset.where(id: building_type_id).for_update.first
          next({ status: :missing }) unless building_type

          buildings_count = building_types.dataset.db[:buildings].where(building_type_id:).count
          next({ status: :blocked, building_type:, dependencies: { buildings: buildings_count } }) if buildings_count.positive?

          deleted = building_types.dataset.where(id: building_type_id).delete
          deleted.positive? ? { status: :deleted, building_type: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        building_types.page(page).per_page(per_page).to_a
      end
    end
  end
end
