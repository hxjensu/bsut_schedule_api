# frozen_string_literal: true

module Admin
  module Actions
    module Subjects
      class Update < Admin::Action
        include Deps[
          repo: "repos.subject_repo",
          validation_contract: "contracts.subjects.update_contract",
          presenter: "presenters.subject_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :subject)
        end
      end
    end
  end
end
