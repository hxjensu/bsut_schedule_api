# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # GET /admin/student_group_semesters/:id/schedule
      #
      # Returns the full schedule grid for a single student-group-semester.
      # This is the student-facing timetable view for a specific group in a specific semester.
      # Read-only — open to any authenticated admin.
      class Schedule < Admin::Action
        authorize_as resource: "student_group_semesters", action: :read

        include Deps[
          repo:                "repos.schedule_event_repo",
          period_repo:         "repos.student_group_semester_period_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.student_group_semesters.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          period_kind = request.params[:period].to_s
          if APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period_kind) &&
             !period_repo.configured?(student_group_semester_id: request.params[:id].to_i, period_kind:)
            return render_json(response, { errors: { period: ["period dates are not configured"] } }, status: 422)
          end

          rows = if request.params[:date]
                   repo.for_group_semester_on_date(
                     group_semester_id: request.params[:id].to_i,
                     date:              Date.parse(request.params[:date].to_s)
                   )
                 elsif request.params[:period].to_s != ""
                   # Period-scoped grid for the builder's period buttons. A lecture
                   # week / credit week / exam session edits its own timetable rather
                   # than the ordinary parity one.
                   repo.for_group_semester_in_period(
                     group_semester_id: request.params[:id].to_i,
                     period_kind:
                   )
                 else
                   repo.for_group_semester(
                     group_semester_id: request.params[:id].to_i
                   )
                 end

          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
