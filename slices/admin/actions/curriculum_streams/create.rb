# frozen_string_literal: true

module Admin
  module Actions
    module CurriculumStreams
      class Create < Admin::Action
        include Deps[
          repo: "repos.curriculum_stream_repo",
          validation_contract: "contracts.curriculum_streams.create_contract",
          presenter: "presenters.curriculum_stream_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :curriculum_stream)
        end
      end
    end
  end
end
