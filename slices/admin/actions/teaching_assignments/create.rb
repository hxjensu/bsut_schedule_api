# frozen_string_literal: true

module Admin
  module Actions
    module TeachingAssignments
      class Create < Admin::Action
        include Deps[
          repo: "repos.teaching_assignment_repo",
          validation_contract: "contracts.teaching_assignments.create_contract",
          presenter: "presenters.teaching_assignment_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :teaching_assignment)
        end
      end
    end
  end
end
