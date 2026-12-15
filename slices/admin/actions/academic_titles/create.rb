# frozen_string_literal: true

module Admin
  module Actions
    module AcademicTitles
      class Create < Admin::Action
        include Deps[
          repo: "repos.academic_title_repo",
          validation_contract: "contracts.academic_titles.create_contract",
          presenter: "presenters.academic_title_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :academic_title)
        end
      end
    end
  end
end
