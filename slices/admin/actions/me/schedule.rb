# frozen_string_literal: true

module Admin
  module Actions
    module Me
      # GET /admin/me/schedule?semester_id=
      #
      # Returns the schedule grid for the current teacher across all their groups
      # in the given semester. Teacher_id is derived from the JWT — no IDOR surface.
      class Schedule < Me::Action
        authorize_as resource: "me_schedule", action: :read

        include Deps[
          repo:                "repos.schedule_event_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.me.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teacher_id  = require_teacher_identity!
          semester_id = request.params[:semester_id].to_i

          rows = repo.for_teacher_in_semester(
            teacher_id:  teacher_id,
            semester_id: semester_id
          )

          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
