# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # GET /admin/student_group_semesters/:id/load
      #
      # Returns all study_load_requirements for a single group-semester enriched with
      # stream_siblings (поток cohort groups sharing the same lecture), teachers,
      # and room reservations. Dispatched by Hanami on GET — the POST on the same path
      # is handled by student_group_semesters.load (the creation endpoint from WS5).
      # Read-only — open to any authenticated admin.
      class LoadView < Admin::Action
        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          sgs_repo:            "repos.student_group_semester_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.load.group_view_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          group_semester_id = request.params[:id].to_i

          # Resolve the semester so the sibling lookup is correctly scoped.
          gs          = sgs_repo.find_by_id(group_semester_id)
          semester_id = gs&.semester_id

          requirements = slr_repo.by_group_semester(group_semester_id: group_semester_id)
          entries      = compose_view.call(requirements: requirements, semester_id: semester_id)

          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
