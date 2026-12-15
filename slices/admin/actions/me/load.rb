# frozen_string_literal: true

module Admin
  module Actions
    module Me
      # GET /admin/me/load?semester_id=
      #
      # Returns all study_load_requirements assigned to the current teacher
      # in the given semester, enriched with stream siblings, rooms, and hours.
      # Reuses the same compose_view pipeline used by the admin teacher-load endpoint
      # but derives teacher_id from the JWT rather than a URL param.
      class Load < Me::Action
        authorize_as resource: "me_load", action: :read

        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.me.load_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teacher_id  = require_teacher_identity!
          semester_id = request.params[:semester_id]&.to_i

          requirements = slr_repo.by_teacher(teacher_id: teacher_id, semester_id: semester_id)
          entries      = compose_view.call(requirements: requirements, semester_id: semester_id)

          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
