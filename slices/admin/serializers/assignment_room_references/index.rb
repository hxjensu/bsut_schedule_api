# frozen_string_literal: true

module Admin
  module Serializers
    module AssignmentRoomReferences
      class Index
        def call(assignment_room_references)
          options = { include: [:teaching_assignment, :room] }
          Admin::Serializers::AssignmentRoomReferenceSerializer.new(assignment_room_references, options).serializable_hash.to_json
        end
      end
    end
  end
end