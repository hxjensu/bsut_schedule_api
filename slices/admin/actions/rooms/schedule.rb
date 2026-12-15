# frozen_string_literal: true

module Admin
  module Actions
    module Rooms
      # GET /admin/rooms/:room_id/schedule?semester_id= | ?date=YYYY-MM-DD
      #
      # Returns the occupancy grid for a specific room — all schedule_events
      # assigned to this room, enriched with subject, group, teacher, time-slot,
      # and week-type. With `date`, only the events of that weekday and active
      # week-type parity are returned; `semester_id` may be combined as an extra
      # scope. Read-only — open to any authenticated admin.
      class Schedule < Admin::Action
        authorize_as resource: "rooms", action: :read

        include Deps[
          repo:                "repos.schedule_event_repo",
          serializer:          "serializers.schedule_grid.index",
          validation_contract: "contracts.rooms.schedule_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = if request.params[:date]
                   date = Date.parse(request.params[:date].to_s)
                   repo.for_room_on_day(
                     room_id:         request.params[:room_id].to_i,
                     day_of_week:     APIGeteway::WeekParity.day_of_week(date),
                     week_type_codes: APIGeteway::WeekParity.codes_for(date),
                     semester_id:     request.params[:semester_id]&.to_i,
                     date:            date
                   )
                 else
                   repo.for_room_in_semester(
                     room_id:     request.params[:room_id].to_i,
                     semester_id: request.params[:semester_id].to_i
                   )
                 end

          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
