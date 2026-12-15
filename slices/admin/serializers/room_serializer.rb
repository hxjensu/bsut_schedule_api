# frozen_string_literal: true

module Admin
  module Serializers
    class RoomSerializer < Admin::Serializer
      set_type :room
      
      attributes :name, :number, :capacity

      belongs_to :building, serializer: Admin::Serializers::BuildingSerializer
      belongs_to :room_type, serializer: Admin::Serializers::RoomTypeSerializer
    end
  end
end
