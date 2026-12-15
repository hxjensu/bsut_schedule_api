# frozen_string_literal: true

module Admin
  module Actions
    module Subjects
      class Create < Admin::Action
        include Deps[
          repo: "repos.subject_repo",
          validation_contract: "contracts.subjects.create_contract",
          presenter: "presenters.subject_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :subject)
        end
      end
    end
  end
end
