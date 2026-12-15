# frozen_string_literal: true

module Admin
  module Serializers
    class RoomAvialabilitySerializer < Admin::Serializer
      set_type :room_avialability
      
      attributes :name, :number

      belongs_to :room, serializer: Admin::Serializers::RoomSerializer
      belongs_to :aviability_type, serializer: Admin::Serializers::AviabilityTypeSerializer
    end
  end
end