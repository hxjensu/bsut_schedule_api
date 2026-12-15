# frozen_string_literal: true

module Admin
  module Serializers
    module StudyLoadRequirements
      class Index
        def call(resource)
          # Matches study_load_requirement_repo#aggregate combine graph:
          #   study_load_requirements.combine(:activity_type, curriculum_stream: [:subject, :kafedra])
          # :student_group and :semester were removed — the schema now uses :student_group_semester
          # (joined via curriculum_stream → student_group_semester). Use load/entry.rb for the
          # enriched load-view response that includes student_group_semester.
          options = {
            include: [
              :activity_type,
              :curriculum_stream,
              :'curriculum_stream.subject',
              :'curriculum_stream.kafedra'
            ]
          }
          Admin::Serializers::StudyLoadRequirementSerializer.new(resource, options).serializable_hash.to_json
        end
      end
    end
  end
end
