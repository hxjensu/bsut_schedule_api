# frozen_string_literal: true

module Admin
  module Actions
    module WeekTypes
      class Create < Admin::Action
        include Deps[
          repo: "repos.week_type_repo",
          validation_contract: "contracts.week_types.create_contract",
          presenter: "presenters.week_type_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :week_type)
        end
      end
    end
  end
end
