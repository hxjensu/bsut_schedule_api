# frozen_string_literal: true

module Admin
  module Actions
    module RoomTypes
      class Update < Admin::Action
        include Deps[
          repo: "repos.room_type_repo",
          validation_contract: "contracts.room_types.update_contract",
          presenter: "presenters.room_type_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :room_type)
        end
      end
    end
  end
end
