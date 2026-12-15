# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      # GET /admin/kafedras/:kafedra_id/curriculum_streams?semester_id=&course=
      #
      # Returns all curriculum streams owned by this kafedra in the given semester,
      # each enriched with subject, student_group_semester, and study_load_requirements.
      # Read-only endpoint — open to any authenticated admin.
      class CurriculumStreams < Admin::Action
        authorize_as resource: "curriculum_streams", action: :read

        include Deps[
          repo:                "repos.curriculum_stream_repo",
          serializer:          "serializers.curriculum_streams.index",
          validation_contract: "contracts.kafedras.curriculum_streams_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          streams = repo.by_kafedra(
            kafedra_id:  request.params[:kafedra_id].to_i,
            semester_id: request.params[:semester_id].to_i,
            course:      request.params[:course]
          )

          render_serialized(response, serializer, streams)
        end
      end
    end
  end
end
