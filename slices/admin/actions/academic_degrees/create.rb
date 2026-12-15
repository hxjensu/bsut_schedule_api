# frozen_string_literal: true

module Admin
  module Actions
    module AcademicDegrees
      class Create < Admin::Action
        include Deps[
          repo: "repos.academic_degree_repo",
          validation_contract: "contracts.academic_degrees.create_contract",
          presenter: "presenters.academic_degree_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :academic_degree)
        end
      end
    end
  end
end
