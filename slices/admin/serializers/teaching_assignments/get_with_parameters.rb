# frozen_string_literal: true

module Admin
  module Serializers
    module TeachingAssignments
      # Previously referenced curriculum_stream.student_group which was removed when the
      # association was renamed to student_group_semester. Kept as a thin wrapper around
      # the standard Index serializer to preserve any existing callers while the new
      # load-view endpoints (serializers/load/entry.rb) handle the enriched load response.
      class GetWithParameters
        def call(assignments)
          Index.new.call(assignments)
        end
      end
    end
  end
end
