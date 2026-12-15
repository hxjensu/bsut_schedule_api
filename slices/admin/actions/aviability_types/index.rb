# frozen_string_literal: true

module Admin
  module Actions
    module AviabilityTypes
      class Index < Admin::Action
        include Deps[
          repo: "repos.aviability_type_repo",
          validation_contract: "contracts.aviability_types.index_contract",
          presenter: "presenters.aviability_type_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          aviability_types = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, aviability_types)
        end
      end
    end
  end
end
