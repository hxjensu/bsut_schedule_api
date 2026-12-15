# frozen_string_literal: true

module Admin
  module Actions
    module RoomReservations
      # PATCH /admin/room_reservations/:id
      # Only re-checks the room/day/slot conflict when the edit actually moves
      # the reservation (room_id, time_slot_id, or reserved_date changes) —
      # editing just the purpose/teacher would otherwise "conflict" with itself,
      # since the conflict check has no other way to know to exclude this row.
      class Update < Admin::Action
        include Deps[
          repo:                "repos.room_reservation_repo",
          validation_contract: "contracts.room_reservations.update_contract",
          presenter:           "presenters.room_reservation_presenter"
        ]

        def handle(request, response)
          valid, result = validate_with(validation_contract, request.params.to_h)
          return render_json(response, { errors: result }, status: 422) unless valid

          attrs = result[:room_reservation].to_h
          id = result[:id]

          record = repo.with_placement_lock do
            current = repo.fetch(id)
            next :not_found unless current

            moving = attrs.key?(:room_id) || attrs.key?(:time_slot_id) || attrs.key?(:reserved_date)
            if moving && repo.conflicts?(
              room_id: attrs[:room_id] || current.room_id,
              time_slot_id: attrs[:time_slot_id] || current.time_slot_id,
              reserved_date: attrs[:reserved_date] || current.reserved_date,
              exclude_id: id
            )
              next :conflict
            end

            repo.update_with_associations(id, attrs)
          end
          return not_found(response) if record == :not_found
          if record == :conflict
            response.status = 409
            response.body = { error: "room already occupied for that date/slot" }.to_json
            return
          end

          present(request, response, presenter, record)
        rescue Sequel::UniqueConstraintViolation
          response.status = 409
          response.body   = { error: "room already occupied for that date/slot" }.to_json
        end

        private

        def not_found(response)
          response.status = 404
          response.body   = { error: "room reservation not found" }.to_json
          nil
        end
      end
    end
  end
end
