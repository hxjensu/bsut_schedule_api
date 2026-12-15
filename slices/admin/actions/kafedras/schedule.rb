# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      # GET /admin/kafedras/:kafedra_id/schedule?semester_id=
      #
      # Returns the full schedule grid for all groups whose curriculum streams are
      # owned by this kafedra in the given semester. Useful for a department-level
      # timetable view. Read-only — open to any authenticated admin.
      class Schedule < Admin::Action
        authorize_as resource: "kafedras", action: :read

        include Deps[
          repo:                "repos.schedule_event_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.kafedras.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.for_kafedra_in_semester(
            kafedra_id:  request.params[:kafedra_id].to_i,
            semester_id: request.params[:semester_id].to_i
          )

          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
