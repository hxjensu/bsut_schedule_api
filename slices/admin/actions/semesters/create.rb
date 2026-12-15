# frozen_string_literal: true

module Admin
  module Actions
    module Semesters
      class Create < Admin::Action
        include Deps[
          repo: "repos.semester_repo",
          validation_contract: "contracts.semesters.create_contract",
          presenter: "presenters.semester_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :semester)
        end
      end
    end
  end
end
