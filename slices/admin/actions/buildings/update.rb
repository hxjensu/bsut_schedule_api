# frozen_string_literal: true

module Admin
  module Actions
    module Buildings
      class Update < Admin::Action
        include Deps[
          repo: "repos.building_repo",
          validation_contract: "contracts.buildings.update_contract",
          presenter: "presenters.building_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :building)
        end
      end
    end
  end
end
