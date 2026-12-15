# frozen_string_literal: true

require "api_geteway/week_parity"
require "api_geteway/queries/schedule_occurrences"

module APIGeteway
  module Queries
    # Room-day/week view: delegates the class schedule to
    # ScheduleOccurrences#for_room, then overlays room_reservations so a room's day
    # shows classes and bookings together in one merged, sorted occurrence list.
    #
    # Receives a ROM relation (schedule_events) as a constructor argument, matching
    # the ScheduleGrid / SchedulePresence / SemesterResolver / ScheduleOccurrences
    # precedent — ROM relations are scoped to the slice container and cannot be
    # resolved globally.
    class RoomOccupancyWindow
      def initialize(schedule_events)
        @db = schedule_events.dataset.naked.db
        @occurrences_query = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
      end

      def call(room_id:, anchor:, date: nil, weeks: 2)
        window = occurrences_query.for_room(room_id: room_id, anchor: anchor, weeks: weeks, date: date)

        reservations = reservations_in_range(room_id, window.start_date, window.end_date)
        merged = (window.occurrences + reservations)
          .sort_by { |o| [o.date, o.time_slot_start_time, o.subgroup_number] }

        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: window.anchor_date, start_date: window.start_date, end_date: window.end_date,
          weeks: window.weeks, occurrences: merged, transfers: window.transfers, holidays: window.holidays
        )
      end

      private

      attr_reader :db, :occurrences_query

      def reservations_in_range(room_id, from_date, to_date_val)
        # The alias belongs in the FROM position: Dataset#as returns an AliasedExpression,
        # which is only meaningful inside a FROM/JOIN list and cannot be chained off.
        db[Sequel[:room_reservations].as(:rr)]
          .join(Sequel[:time_slots].as(:ts), Sequel[:ts][:id] => Sequel[:rr][:time_slot_id])
          .join(Sequel[:rooms].as(:rm),      Sequel[:rm][:id] => Sequel[:rr][:room_id])
          .join(Sequel[:teachers].as(:t),    Sequel[:t][:id]  => Sequel[:rr][:teacher_id])
          .where(Sequel[:rr][:room_id] => room_id.to_i, Sequel[:rr][:status] => "active")
          .where(Sequel[:rr][:reserved_date] => from_date..to_date_val)
          .select(
            Sequel[:rr][:id], Sequel[:rr][:reserved_date], Sequel[:rr][:purpose],
            Sequel[:ts][:id].as(:time_slot_id),
            Sequel[:ts][:start_time].as(:time_slot_start_time),
            Sequel[:ts][:end_time].as(:time_slot_end_time),
            Sequel[:rm][:id].as(:room_id), Sequel[:rm][:name].as(:room_name), Sequel[:rm][:number].as(:room_number),
            Sequel[:t][:id].as(:teacher_id), Sequel[:t][:last_name], Sequel[:t][:first_name], Sequel[:t][:middle_name]
          )
          .all
          .map { |row| build_reservation_occurrence(row) }
      end

      # Builds an Occurrence for a room_reservations row: state "reserved", the
      # reservation's own date/time_slot/room, `purpose` standing in for the subject,
      # a fixed "Бронирование" activity type, the reserving teacher as the sole
      # teacher entry, and nil for every field that only makes sense for a real
      # class (group/course/kafedra/etc).
      def build_reservation_occurrence(row)
        APIGeteway::Queries::Occurrence.new(
          id: row[:id], day_of_week: APIGeteway::WeekParity.day_of_week(row[:reserved_date]),
          specific_date: nil, subgroup_number: 0, status: "reserved", is_manual_change: false,
          time_slot_id: row[:time_slot_id], time_slot_start_time: row[:time_slot_start_time],
          time_slot_end_time: row[:time_slot_end_time],
          week_type_id: nil, week_type_name: nil,
          room_id: row[:room_id], room_name: row[:room_name], room_number: row[:room_number],
          subject_id: nil, subject_name: row[:purpose], subject_short_name: nil,
          group_id: nil, group_year_of_admission: nil, group_semester_id: nil, course: nil,
          kafedra_id: nil, kafedra_name: nil,
          activity_type_id: nil, activity_type_name: "Бронирование",
          teachers: [
            { "id" => row[:teacher_id], "last_name" => row[:last_name],
              "first_name" => row[:first_name], "middle_name" => row[:middle_name] }
          ],
          speciality_name: nil, group_display_name: nil, additional_rooms: [],
          date: row[:reserved_date], state: "reserved", original_date: nil,
          transfer_id: nil, transfer_reason: nil
        )
      end
    end
  end
end
