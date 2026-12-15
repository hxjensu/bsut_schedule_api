# frozen_string_literal: true

module Admin
  module Actions
    module AviabilityTypes
      class Update < Admin::Action
        include Deps[
          repo: "repos.aviability_type_repo",
          validation_contract: "contracts.aviability_types.update_contract",
          presenter: "presenters.aviability_type_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :aviability_type)
        end
      end
    end
  end
end
