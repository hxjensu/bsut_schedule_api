# frozen_string_literal: true

module Admin
  module Serializers
    module RoomTypes
      class Index
        def call(room_types)
          options = { include: [:activity_type] }
          
          Admin::Serializers::RoomTypeSerializer.new(room_types, options).serializable_hash.to_json
        end
      end
    end
  end
end