# frozen_string_literal: true

module Admin
  module Actions
    module StudyLoadRequirements
      class Create < Admin::Action
        include Deps[
          repo: "repos.study_load_requirement_repo",
          validation_contract: "contracts.study_load_requirements.create_contract",
          presenter: "presenters.study_load_requirement_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :study_load_requirement)
        end
      end
    end
  end
end
