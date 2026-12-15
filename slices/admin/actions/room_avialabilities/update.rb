# frozen_string_literal: true

module Admin
  module Actions
    module RoomAvialabilities
      class Update < Admin::Action
        include Deps[
          repo: "repos.room_avialability_repo",
          validation_contract: "contracts.room_avialabilities.update_contract",
          presenter: "presenters.room_avialability_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id = request.params[:id]
          attrs = request.params[:room_avialability]
          aviability = repo.update_with_associations(id, attrs)

          present(request, response, presenter, aviability)
        end
      end
    end
  end
end
