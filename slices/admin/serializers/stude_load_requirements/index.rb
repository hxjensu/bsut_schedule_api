# frozen_string_literal: true

module Admin
  module Serializers
    module StudyLoadRequirements
      class Index
        def call(requirements)
          options = { include: [:activity_type, :curriculum_stream => [:student_group, :subject, :semester, :kafedra]] }
          Admin::Serializers::StudyLoadRequirementSerializer.new(requirements, options).serializable_hash.to_json
        end
      end
    end
  end
end