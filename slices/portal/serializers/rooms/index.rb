# frozen_string_literal: true

class Portal::Serializers::Rooms::Index
  def call(rooms)
    options = { include: [:building, :room_type] }

    Portal::Serializers::RoomSerializer.new(rooms, options).serializable_hash.to_json
  end
end
