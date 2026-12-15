# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      # GET /admin/faculties/:faculty_id/load?semester_id=
      #
      # Returns all study_load_requirements for every group-semester under a faculty
      # in the given semester. Each line is enriched with stream_siblings, teachers,
      # and room reservations. Read-only — open to any authenticated admin.
      class Load < Admin::Action
        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.load.faculty_view_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          faculty_id  = request.params[:faculty_id].to_i
          semester_id = request.params[:semester_id].to_i

          requirements = slr_repo.by_faculty(faculty_id: faculty_id, semester_id: semester_id)
          entries      = compose_view.call(requirements: requirements, semester_id: semester_id)

          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
