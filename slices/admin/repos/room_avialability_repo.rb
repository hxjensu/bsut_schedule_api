# frozen_string_literal: true

module Admin
  module Repos
    class RoomAvialabilityRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def by_room_id(room_id)
        aggregate.where(room_id: room_id).to_a
      end

      def search_by_params(type_id:, number_filters: {}, page: nil, per_page: nil)
        query = room_avialabilities.where(aviability_type_id: type_id)

        # Постепенно наслаиваем условия в зависимости от переданных фильтров
        query = query.where(number: number_filters[:eq])          if number_filters[:eq]
        query = query.where { number >= number_filters[:gte] }    if number_filters[:gte]
        query = query.where { number <= number_filters[:lte] }    if number_filters[:lte]
        query = query.page(page).per_page(per_page)               if page && per_page

        query.combine(:room, :aviability_type).to_a
      end

      private

      def aggregate
        room_avialabilities.combine(:room, :aviability_type)
      end
    end
  end
end
