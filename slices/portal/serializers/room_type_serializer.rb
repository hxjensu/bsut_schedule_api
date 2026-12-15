# frozen_string_literal: true

class Portal::Serializers::RoomTypeSerializer < Portal::Serializer
  set_type :room_type
  attributes :name
end
