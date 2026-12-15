# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      class ScheduleOccurrences < Admin::Action
        authorize_as resource: "student_group_semesters", action: :read

        include Deps[
          repo: "repos.schedule_event_repo",
          validation_contract: "contracts.student_group_semesters.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          return render_json(response, { errors: { date: ["is required"] } }, status: 422) unless request.params[:date]

          date = Date.parse(request.params[:date].to_s)
          window = repo.occurrences_for_group_semester_on_date(group_semester_id: request.params[:id].to_i, date:)
          render_json(response, Admin::Serializers::OccurrenceWindowSerializer.call(window))
        end
      end
    end
  end
end
