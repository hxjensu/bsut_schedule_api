# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      # GET /admin/teachers/:teacher_id/load?semester_id=
      #
      # Returns all study_load_requirements assigned to this teacher in the given semester,
      # each enriched with stream_siblings (поток cohort), teachers, and room reservations.
      # Read-only endpoint — open to any authenticated admin (no write tier).
      class Load < Admin::Action
        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.load.teacher_view_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teacher_id  = request.params[:teacher_id].to_i
          semester_id = request.params[:semester_id]&.to_i

          requirements = slr_repo.by_teacher(teacher_id: teacher_id, semester_id: semester_id)
          entries      = compose_view.call(requirements: requirements, semester_id: semester_id)

          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
