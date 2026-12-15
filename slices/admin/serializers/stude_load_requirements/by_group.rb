# frozen_string_literal: true

module Admin
  module Serializers
    module StudyLoadRequirements
      # Previously referenced curriculum_stream.student_group and curriculum_stream.semester,
      # both removed in schema migrations (student_group → student_group_semester;
      # semester joined via student_group_semester). Kept as a thin wrapper around
      # the standard Index serializer. The enriched load-view response is now handled
      # by serializers/load/entry.rb for the new WS9 endpoints.
      class ByGroup
        def call(requirements)
          Index.new.call(requirements)
        end
      end
    end
  end
end
