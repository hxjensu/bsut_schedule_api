# frozen_string_literal: true

module Admin
  module Actions
    module Specialities
      class Index < Admin::Action
        include Deps[
          repo: "repos.speciality_repo",
          validation_contract: "contracts.specialities.index_contract",
          presenter: "presenters.speciality_presenter"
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
