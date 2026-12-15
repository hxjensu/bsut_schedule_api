# frozen_string_literal: true

module Admin
  module Actions
    module Subjects
      class Index < Admin::Action
        include Deps[
          repo: "repos.subject_repo",
          validation_contract: "contracts.subjects.index_contract",
          presenter: "presenters.subject_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          subjects = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, subjects)
        end
      end
    end
  end
end
