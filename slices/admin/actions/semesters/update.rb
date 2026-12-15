# frozen_string_literal: true

module Admin
  module Actions
    module Semesters
      class Update < Admin::Action
        include Deps[
          repo: "repos.semester_repo",
          validation_contract: "contracts.semesters.update_contract",
          presenter: "presenters.semester_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :semester)
        end
      end
    end
  end
end
