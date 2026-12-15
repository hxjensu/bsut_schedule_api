# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      # GET /admin/schedule/load?semester_id=<id>&faculty_id=<id>
      #
      # Returns all study_load_requirements for the given semester (optionally scoped
      # to a faculty), enriched with actual_hours, control_sum, week_breakdown,
      # teachers, reserved rooms, and stream siblings. Read-only.
      class LoadOverview < Admin::Action
        authorize_as resource: "load_overview", action: :read

        include Deps[
          slr_repo:            "repos.study_load_requirement_repo",
          compose_view:        "load.compose_view",
          entry_serializer:    "serializers.load.entry",
          validation_contract: "contracts.load.overview_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          semester_id = request.params[:semester_id].to_i
          faculty_id  = request.params[:faculty_id]&.to_i

          requirements = if faculty_id
                           slr_repo.by_faculty(faculty_id: faculty_id, semester_id: semester_id)
                         else
                           slr_repo.by_semester(semester_id: semester_id)
                         end

          entries = compose_view.call(requirements: requirements, semester_id: semester_id)
          render_serialized(response, entry_serializer, entries)
        end
      end
    end
  end
end
