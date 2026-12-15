# frozen_string_literal: true

module Admin
  module Actions
    module RoomAvialabilities
      class Create < Admin::Action
        include Deps[
          repo: "repos.room_avialability_repo",
          validation_contract: "contracts.room_avialabilities.create_contract",
          presenter: "presenters.room_avialability_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :room_avialability)
        end
      end
    end
  end
end
