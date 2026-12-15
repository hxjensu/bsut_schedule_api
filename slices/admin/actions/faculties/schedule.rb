# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Schedule < Admin::Action
        include Deps[
          repo:                "repos.schedule_event_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.faculties.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.for_faculty_in_semester(
            faculty_id: request.params[:faculty_id],
            semester_id: request.params[:semester_id]
          )
          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
