# frozen_string_literal: true

module Admin
  module Actions
    module AcademicDegrees
      class Index < Admin::Action
        include Deps[
          repo: "repos.academic_degree_repo",
          validation_contract: "contracts.academic_degrees.index_contract",
          presenter: "presenters.academic_degree_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          list = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, list)
        end
      end
    end
  end
end
