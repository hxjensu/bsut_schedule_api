# frozen_string_literal: true

module Admin
  module Actions
    module Buildings
      class Index < Admin::Action
        include Deps[
          repo: "repos.building_repo",
          validation_contract: "contracts.buildings.index_contract",
          presenter: "presenters.building_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          buildings = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, buildings)
        end
      end
    end
  end
end
