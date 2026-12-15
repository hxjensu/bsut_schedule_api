# frozen_string_literal: true

module Admin
  module Serializers
    class TeachingAssignmentSerializer < Admin::Serializer
      set_type :teaching_assignment
    
      belongs_to :teacher_on_kafedra, serializer: TeacherOnKafedraSerializer
      belongs_to :load_requirement, serializer: StudyLoadRequirementSerializer
      # See the comment on StudyLoadRequirementSerializer's has_many for why this needs
      # both a Proc serializer and lazy_load_data.
      has_many :assignment_room_references, serializer: ->(*) { Admin::Serializers::AssignmentRoomReferenceSerializer },
                                             lazy_load_data: true
    end
  end
end