# frozen_string_literal: true

module Admin
  module Actions
    module RoomReservations
      # POST /admin/room_reservations
      # Validates against both the room_reservations unique index (DB-level) and
      # active schedule_events occupying that room/day/slot (app-level — see
      # RoomReservationRepo#conflicts?). 409 if occupied either way.
      class Create < Admin::Action
        include Deps[
          repo:                "repos.room_reservation_repo",
          validation_contract: "contracts.room_reservations.create_contract",
          presenter:           "presenters.room_reservation_presenter"
        ]

        def handle(request, response)
          valid, result = validate_with(validation_contract, request.params.to_h)
          return render_json(response, { errors: result }, status: 422) unless valid

          attrs = result[:room_reservation]
          record = repo.with_placement_lock do
            next nil if repo.conflicts?(room_id: attrs[:room_id], time_slot_id: attrs[:time_slot_id], reserved_date: attrs[:reserved_date])

            repo.create_with_associations(repo.writable(attrs).merge(created_by_id: current_account.id))
          end
          unless record
            response.status = 409
            response.body   = { error: "room already occupied for that date/slot" }.to_json
            return
          end

          present(request, response, presenter, record, status: 201)
        rescue Sequel::UniqueConstraintViolation
          response.status = 409
          response.body   = { error: "room already occupied for that date/slot" }.to_json
        end
      end
    end
  end
end
