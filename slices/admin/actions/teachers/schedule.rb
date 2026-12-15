# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      # GET /admin/teachers/:teacher_id/schedule?semester_id= | ?date=YYYY-MM-DD
      #
      # Returns the full schedule grid for a single teacher across all their groups.
      # With `semester_id`, the whole semester grid; with `date`, only the events of
      # that weekday and active week-type parity (semester_id may be combined as an
      # extra scope). Read-only — open to any authenticated admin.
      class Schedule < Admin::Action
        authorize_as resource: "teachers", action: :read

        include Deps[
          repo:                "repos.schedule_event_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.teachers.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = if request.params[:date]
                   date = Date.parse(request.params[:date].to_s)
                   repo.for_teacher_on_day(
                     teacher_id:      request.params[:teacher_id].to_i,
                     day_of_week:     APIGeteway::WeekParity.day_of_week(date),
                     week_type_codes: APIGeteway::WeekParity.codes_for(date),
                     semester_id:     request.params[:semester_id]&.to_i,
                     date:            date
                   )
                 else
                   repo.for_teacher_in_semester(
                     teacher_id:  request.params[:teacher_id].to_i,
                     semester_id: request.params[:semester_id].to_i
                   )
                 end

          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
