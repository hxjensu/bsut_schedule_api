# frozen_string_literal: true

module Admin
  module Serializers
    module Rooms
      # Serializes a room's OccurrenceWindow (as returned by RoomOccupancyRepo#window,
      # i.e. APIGeteway::Queries::RoomOccupancyWindow overlaying room_reservations onto
      # APIGeteway::Queries::ScheduleOccurrences#for_room) into the plain-JSON
      # "Occurrence window" shape (spec decision D6).
      #
      # meta.semester is always null here: a room spans many groups, each on its own
      # semester window, so there is no single semester to report for a room view
      # (unlike the portal group-schedule endpoint).
      class Occupancy
        def call(window)
          Admin::Serializers::OccurrenceWindowSerializer.call(window, semester: nil).to_json
        end
      end
    end
  end
end
