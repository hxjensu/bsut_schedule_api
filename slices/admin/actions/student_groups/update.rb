# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class Update < Admin::Action
        include Deps[
          repo: "repos.student_group_repo",
          validation_contract: "contracts.student_groups.update_contract",
          presenter: "presenters.student_group_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :student_group)
        end
      end
    end
  end
end
