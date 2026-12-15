# frozen_string_literal: true

module Admin
  module Serializers
    class RoomTypeSerializer < Admin::Serializer
      set_type :room_type
      
      attributes :name

      belongs_to :activity_type, serializer: Admin::Serializers::ActivityTypeSerializer
    end
  end
end