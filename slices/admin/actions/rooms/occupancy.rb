# frozen_string_literal: true

module Admin
  module Actions
    module Rooms
      # GET /admin/rooms/:room_id/occupancy?date=YYYY-MM-DD
      #
      # Real calendar occupancy for one room: schedule_events occurrences resolved
      # onto actual dates, event_transfers applied, room_reservations overlaid
      # (state "reserved"), holidays listed. With `date`, the window is exactly that
      # single day; without it, Moscow "today" (APIGeteway::Calendar::Clock.today)
      # plus the following week. Read-only — open to any authenticated admin, matching
      # the sibling Rooms::Schedule action (design decision: same tier as the existing
      # semester-scoped room schedule endpoint).
      class Occupancy < Admin::Action
        authorize_as resource: "rooms", action: :read

        include Deps[
          repo:                "repos.room_occupancy_repo",
          serializer:          "serializers.rooms.occupancy",
          validation_contract: "contracts.rooms.occupancy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          date       = parse_date(date_param, response)
          return if date_param && date.nil?

          window = repo.window(
            room_id: request.params[:room_id].to_i,
            anchor:  date || APIGeteway::Calendar::Clock.today,
            date:    date
          )

          render_serialized(response, serializer, window)
        end

        private

        # nil for a missing `date` param (not an error); parses `date` when present,
        # rescuing ArgumentError/TypeError from Date.parse (via
        # APIGeteway::Calendar::Clock.anchor) into the house 422 shape — same pattern
        # as Portal::Actions::Groups::Now#parse_datetime / Portal::Actions::Rooms::
        # Occupancy#parse_datetime.
        def parse_date(date_param, response)
          return nil if date_param.nil?

          APIGeteway::Calendar::Clock.anchor(date_param)
        rescue ArgumentError, TypeError
          response.status = 422
          response.format = :json
          response.body   = { errors: { date: ["is not a valid date"] } }.to_json
          nil
        end
      end
    end
  end
end
