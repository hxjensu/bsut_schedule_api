# frozen_string_literal: true

module Admin
  module Actions
    module RoomAvialabilities
      class Index < Admin::Action
        include Deps[
          repo: "repos.room_avialability_repo",
          validation_contract: "contracts.room_avialabilities.index_contract",
          presenter: "presenters.room_avialability_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          room_avialabilities = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, room_avialabilities)
        end
      end
    end
  end
end
