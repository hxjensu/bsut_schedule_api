# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # GET /admin/student_group_semesters/:id/curriculum_streams?course=
      #
      # Returns all curriculum streams for this group-semester (the "поток" content lines).
      # Read-only endpoint — open to any authenticated admin.
      class CurriculumStreams < Admin::Action
        authorize_as resource: "curriculum_streams", action: :read

        include Deps[
          repo:                "repos.curriculum_stream_repo",
          serializer:          "serializers.curriculum_streams.index",
          validation_contract: "contracts.student_group_semesters.curriculum_streams_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          streams = repo.by_group(
            group_semester_id: request.params[:id].to_i,
            course:            request.params[:course]
          )

          render_serialized(response, serializer, streams)
        end
      end
    end
  end
end
