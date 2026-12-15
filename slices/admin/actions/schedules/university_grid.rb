# frozen_string_literal: true

module Admin
  module Actions
    module Schedules
      # GET /admin/schedule/grid?semester_id=<id>
      # The whole-university recurring grid is a global scheduling read.
      class UniversityGrid < Admin::Action
        authorize_as resource: "faculties", action: :read

        include Deps[
          repo: "repos.schedule_event_repo",
          serializer: "serializers.schedule_grid.index",
          validation_contract: "contracts.schedules.university_grid_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          return render_json(response, { error: "forbidden" }, status: 403) unless permitted?

          rows = repo.for_semester(semester_id: request.params[:semester_id].to_i)
          render_serialized(response, serializer, rows)
        end

        private

        def permitted?
          current_account.super_admin? || current_account.scheduler?
        end
      end
    end
  end
end
