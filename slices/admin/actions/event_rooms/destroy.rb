# frozen_string_literal: true

module Admin
  module Actions
    module EventRooms
      # DELETE /admin/event_rooms/:id
      #
      # Detaches an additional room. The primary room cannot be removed this way —
      # it lives on schedule_events and is NOT NULL, so an event always keeps at
      # least one room.
      class Destroy < Admin::Action
        authorize_as resource: "schedule_events", action: :update

        include Deps[
          repo:                "repos.event_room_repo",
          event_repo:          "repos.schedule_event_repo",
          validation_contract: "contracts.event_rooms.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = event_repo.with_placement_lock { repo.delete(request.params[:id]) }
          return render_json(response, { error: "Event room not found" }, status: 404) unless record

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = record.to_h
          response.status = 204
        end
      end
    end
  end
end
