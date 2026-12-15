# frozen_string_literal: true

module Admin
  module Serializers
    module Rooms
      class Index
        def call(rooms)
          options = { include: [:building, :room_type] }
          
          Admin::Serializers::RoomSerializer.new(rooms, options).serializable_hash.to_json
        end
      end
    end
  end
end