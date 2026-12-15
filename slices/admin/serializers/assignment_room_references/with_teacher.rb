# frozen_string_literal: true

module Admin
  module Serializers
    module AssignmentRoomReferences
      class WithTeacher
        def call(assignment_room_references)
          options = { include: [
              :teaching_assignment => [
                :teacher_on_kafedra,
                :kafedra,
                :study_load_requirement => [ 
                  :curriculum_stream => [
                    :student_group,
                    :subject,
                    :kafedra
                  ] 
                ] 
              ] 
            ] 
          }
          Admin::Serializers::AssignmentRoomReferenceSerializer.new(assignment_room_references, options).serializable_hash.to_json
        end
      end
    end
  end
end