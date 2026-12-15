# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      # GET /admin/kafedras/:kafedra_id/load?semester_id=
      #
      # Returns all study_load_requirements owned by this kafedra in the given semester,
      # each enriched with stream_siblings (поток cohort), teachers, room reservations,
      # and actual/control hours (via ComposeView). Mirrors the faculty and teacher load views.
      # Read-only endpoint — open to any authenticated admin.
      class Load < Admin::Action
        authorize_as resource: "kafedras", action: :read

        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.load.kafedra_view_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          kafedra_id  = request.params[:kafedra_id].to_i
          semester_id = request.params[:semester_id].to_i

          requirements = slr_repo.by_kafedra(kafedra_id: kafedra_id, semester_id: semester_id)
          entries      = compose_view.call(requirements: requirements, semester_id: semester_id)

          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
