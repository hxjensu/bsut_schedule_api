# frozen_string_literal: true

module Admin
  module Actions
    module Rooms
      class Create < Admin::Action
        include Deps[
          repo: "repos.room_repo",
          validation_contract: "contracts.rooms.create_contract",
          presenter: "presenters.room_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :room)
        end
      end
    end
  end
end
