# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Index < Admin::Action
        include Deps[
          repo: "repos.faculty_repo",
          validation_contract: "contracts.faculties.index_contract",
          presenter: "presenters.faculty_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          faculties = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, faculties)
        end
      end
    end
  end
end
