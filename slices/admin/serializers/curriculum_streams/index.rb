# frozen_string_literal: true

module Admin
  module Serializers
    module CurriculumStreams
      class Index
        # Single source of truth for the association graph this serializer needs — also
        # used by CurriculumStreamRepo#aggregate_details to build the matching DB combine,
        # so the two can't drift out of sync (a prior drift here crashed with
        # ROM::Struct::MissingAttribute: the teaching_assignments chain was requested here
        # but never combined, since aggregate_details borrowed the narrower
        # CurriculumStreamPresenter graph instead of this one).
        INCLUDE_PATHS = %w[
          kafedra subject
          study_load_requirements study_load_requirements.activity_type
          study_load_requirements.teaching_assignments
          study_load_requirements.teaching_assignments.teacher_on_kafedra
          study_load_requirements.teaching_assignments.assignment_room_references
          study_load_requirements.teaching_assignments.assignment_room_references.room
        ].freeze

        def call(resource)
          Admin::Serializers::CurriculumStreamSerializer.new(resource, include: INCLUDE_PATHS)
                                                          .serializable_hash.to_json
        end
      end
    end
  end
end
