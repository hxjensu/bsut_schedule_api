# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # POST and PATCH /admin/student_group_semesters/:id/periods — one row per
      # period_kind, upserted by (student_group_semester_id, period_kind). Both verbs
      # route here since the operation is the same either way: create on first write,
      # update thereafter.
      class Periods < Admin::Action
        authorize_as resource: "student_group_semester_periods", action: :create

        include Deps[
          repo:                "repos.student_group_semester_period_repo",
          event_repo:          "repos.schedule_event_repo",
          validation_contract: "contracts.student_group_semester_periods.upsert_contract",
          presenter:           "presenters.student_group_semester_period_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          period = request.params[:period]
          record = event_repo.with_placement_lock do
            repo.upsert(
              student_group_semester_id: request.params[:id],
              period_kind:                period[:period_kind],
              start_date:                 period[:start_date],
              end_date:                   period[:end_date]
            )
          end
          present(request, response, presenter, record)
        end
      end
    end
  end
end
