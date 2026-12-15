# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Update < Admin::Action
        include Deps[
          repo: "repos.faculty_repo",
          validation_contract: "contracts.faculties.update_contract",
          presenter: "presenters.faculty_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :faculty)
        end
      end
    end
  end
end
