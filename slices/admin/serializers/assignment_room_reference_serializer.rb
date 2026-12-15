# frozen_string_literal: true

require "jsonapi/serializer"

module Admin
  module Serializers
    class AssignmentRoomReferenceSerializer < Admin::Serializer
      set_type :assignment_room_reference
      
      attributes :priority_level

      belongs_to :teaching_assignment, serializer: Admin::Serializers::TeachingAssignmentSerializer
      belongs_to :room, serializer: Admin::Serializers::RoomSerializer
    end
  end
end