# frozen_string_literal: true

class Portal::Serializers::RoomSerializer < Portal::Serializer
  set_type :room
  attributes :name, :number

  belongs_to :building,  serializer: Portal::Serializers::BuildingSerializer
  belongs_to :room_type, serializer: Portal::Serializers::RoomTypeSerializer
end
