# frozen_string_literal: true

module Admin
  module Actions
    module Specialities
      class Update < Admin::Action
        include Deps[
          repo: "repos.speciality_repo",
          validation_contract: "contracts.specialities.update_contract",
          presenter: "presenters.speciality_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :speciality)
        end
      end
    end
  end
end
