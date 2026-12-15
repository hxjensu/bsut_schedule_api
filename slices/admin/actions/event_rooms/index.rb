# frozen_string_literal: true

module Admin
  module Actions
    module EventRooms
      # GET /admin/event_rooms?event_id=1
      #
      # The ADDITIONAL rooms attached to one schedule event. The primary room is not
      # included — read it from the event itself (schedule_events.room_id, exposed on
      # the schedule grid as room_id/room_name/room_number).
      class Index < Admin::Action
        authorize_as resource: "schedule_events", action: :read

        include Deps[
          repo:                "repos.event_room_repo",
          validation_contract: "contracts.event_rooms.index_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.for_event(request.params[:event_id])
          render_json(response, { data: rows.map { |row| serialize(row) } })
        end

        private

        def serialize(row)
          room = row.room
          {
            id:          row.id,
            event_id:    row.event_id,
            room_id:     row.room_id,
            room_name:   room&.name,
            room_number: room&.number
          }
        end
      end
    end
  end
end
