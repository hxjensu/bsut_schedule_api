# frozen_string_literal: true

module Admin
  module Actions
    module RoomReservations
      # DELETE /admin/room_reservations/:id — soft delete (status: cancelled).
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.room_reservation_repo",
          validation_contract: "contracts.room_reservations.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.cancel(request.params[:id])

          unless record
            response.status = 404
            response.body   = { error: "room reservation not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = record.to_h

          response.status = 204
        end
      end
    end
  end
end
