# frozen_string_literal: true

module Admin
  module Repos
    class RoomTypeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        room_type_id = Integer(id)

        transaction do
          room_type = room_types.dataset.where(id: room_type_id).for_update.first
          next({ status: :missing }) unless room_type

          rooms_count = room_types.dataset.db[:rooms].where(room_type_id:).count
          next({ status: :blocked, room_type:, dependencies: { rooms: rooms_count } }) if rooms_count.positive?

          deleted = room_types.dataset.where(id: room_type_id).delete
          deleted.positive? ? { status: :deleted, room_type: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      private

      def aggregate
        room_types.combine(:activity_type)
      end
    end
  end
end
