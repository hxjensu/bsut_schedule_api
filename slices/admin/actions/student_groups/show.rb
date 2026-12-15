# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class Show < Admin::Action
        include Deps[
          repo:      "repos.student_group_repo",
          presenter: "presenters.student_group_presenter"
        ]

        def handle(request, response)
          record = repo.show(request.params[:id])
          unless record
            response.status = 404
            response.format = :json
            response.body   = { error: "Student group not found" }.to_json
            return
          end
          present(request, response, presenter, record)
        end
      end
    end
  end
end
