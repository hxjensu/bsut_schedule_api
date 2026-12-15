# frozen_string_literal: true

module Admin
  module Actions
    module AcademicTitles
      class Update < Admin::Action
        include Deps[
          repo: "repos.academic_title_repo",
          validation_contract: "contracts.academic_titles.update_contract",
          presenter: "presenters.academic_title_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :academic_title)
        end
      end
    end
  end
end
