# frozen_string_literal: true

module Admin
  module Actions
    module Specialities
      class Create < Admin::Action
        include Deps[
          repo: "repos.speciality_repo",
          validation_contract: "contracts.specialities.create_contract",
          presenter: "presenters.speciality_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :speciality)
        end
      end
    end
  end
end
