# frozen_string_literal: true

module Admin
  module Actions
    module TeachingAssignments
      class Show < Admin::Action
        include Deps[
          repo:      "repos.teaching_assignment_repo",
          presenter: "presenters.teaching_assignment_presenter"
        ]

        def handle(request, response)
          record = repo.show(request.params[:id])
          unless record
            response.status = 404
            response.format = :json
            response.body   = { error: "Teaching assignment not found" }.to_json
            return
          end
          present(request, response, presenter, record)
        end
      end
    end
  end
end
