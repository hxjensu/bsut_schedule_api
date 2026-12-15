# frozen_string_literal: true

module Admin
  module Actions
    module BuildingTypes
      class Update < Admin::Action
        include Deps[
          repo: "repos.building_type_repo",
          validation_contract: "contracts.building_types.update_contract",
          presenter: "presenters.building_type_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :building_type)
        end
      end
    end
  end
end
