# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Create < Admin::Action
        include Deps[
          repo: "repos.faculty_repo",
          validation_contract: "contracts.faculties.create_contract",
          presenter: "presenters.faculty_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :faculty)
        end
      end
    end
  end
end
