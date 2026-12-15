# frozen_string_literal: true

module Admin
  module Actions
    module CurriculumStreams
      class Update < Admin::Action
        include Deps[
          repo: "repos.curriculum_stream_repo",
          validation_contract: "contracts.curriculum_streams.update_contract",
          presenter: "presenters.curriculum_stream_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :curriculum_stream)
        end
      end
    end
  end
end
