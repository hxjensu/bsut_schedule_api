# frozen_string_literal: true

module Admin
  module Serializers
    module TeachingAssignments
      # Standard wrapper for the TeachingAssignmentSerializer.
      # Includes teacher_on_kafedra, kafedra, load_requirement, activity_type,
      # and curriculum_stream with student_group_semester (the current association name —
      # previously student_group which was removed in a schema migration).
      class Index
        def call(assignments)
          options = {
            include: [
              :teacher_on_kafedra,
              :'teacher_on_kafedra.teacher',
              :'teacher_on_kafedra.kafedra',
              :load_requirement,
              :'load_requirement.activity_type',
              :'load_requirement.curriculum_stream',
              :'load_requirement.curriculum_stream.student_group_semester',
              :'load_requirement.curriculum_stream.kafedra',
              :'load_requirement.curriculum_stream.subject'
            ]
          }
          Admin::Serializers::TeachingAssignmentSerializer.new(assignments, options).serializable_hash.to_json
        end
      end
    end
  end
end
