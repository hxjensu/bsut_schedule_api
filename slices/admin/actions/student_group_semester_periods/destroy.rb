# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesterPeriods
      # DELETE /admin/student_group_semester_periods/:id
      #
      # Periods could be created and upserted but never removed — there was no
      # route for it, so a period added by mistake was permanent. That matters
      # more than it sounds: a dated lecture_week / credit_week / exam_session
      # period REPLACES the ordinary parity schedule for the dates it covers, so
      # a stray period silently blanks part of a group's timetable.
      class Destroy < Admin::Action
        authorize_as resource: "student_group_semester_periods", action: :delete

        include Deps[
          repo:                "repos.student_group_semester_period_repo",
          event_repo:          "repos.schedule_event_repo",
          validation_contract: "contracts.student_group_semester_periods.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = event_repo.with_placement_lock { repo.delete(request.params[:id]) }
          return render_json(response, { error: "Period not found" }, status: 404) unless record

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = record.to_h
          response.status = 204
        end
      end
    end
  end
end
