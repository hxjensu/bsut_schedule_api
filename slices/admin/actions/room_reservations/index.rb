# frozen_string_literal: true

module Admin
  module Actions
    module RoomReservations
      # GET /admin/room_reservations?room_id=&date_from=&date_to=
      class Index < Admin::Action
        include Deps[
          repo:                "repos.room_reservation_repo",
          validation_contract: "contracts.room_reservations.index_contract",
          presenter:           "presenters.room_reservation_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          p = request.params
          reservations = repo.filtered(
            room_id:   p[:room_id],
            date_from: p[:date_from],
            date_to:   p[:date_to],
            page:      (p[:page] || 1).to_i,
            per_page:  (p[:per_page] || 50).to_i
          )
          present(request, response, presenter, reservations)
        end
      end
    end
  end
end
