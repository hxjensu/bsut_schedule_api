# frozen_string_literal: true

module Admin
  module Actions
    module Rooms
      class Update < Admin::Action
        include Deps[
          repo: "repos.room_repo",
          validation_contract: "contracts.rooms.update_contract",
          presenter: "presenters.room_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :room)
        end
      end
    end
  end
end
