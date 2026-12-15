# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # GET /admin/student_group_semesters/:id/periods
      class PeriodsIndex < Admin::Action
        include Deps[
          repo:      "repos.student_group_semester_period_repo",
          presenter: "presenters.student_group_semester_period_presenter"
        ]

        def handle(request, response)
          periods = repo.for_group_semester(request.params[:id])
          present(request, response, presenter, periods)
        end
      end
    end
  end
end
