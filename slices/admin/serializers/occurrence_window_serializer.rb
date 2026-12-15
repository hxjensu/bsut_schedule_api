# frozen_string_literal: true

module Admin
  module Serializers
    # Shared PORO serializer for the "Occurrence window" response shape (spec decision
    # D6, docs/superpowers/specs/2026-07-31-date-resolved-schedule-design.md): a plain
    # JSON payload carrying `meta` plus three parallel collections
    # (occurrences/transfers/holidays), which JSON:API has no clean single-resource
    # place for. NOT a JSONAPI::Serializer subclass — deliberately.
    #
    # Admin is an authenticated surface, so unlike the portal equivalent this keeps
    # every internal id (room_id, subject_id, kafedra_id, activity_type_id, group_id,
    # time_slot_id, week_type_id, the schedule event id) so admin UIs can build links
    # and drag targets directly off the payload.
    #
    # Consumed by any admin endpoint returning an
    # APIGeteway::Queries::OccurrenceWindow (or the
    # RoomOccupancyWindow-flavoured one, which carries the same struct shape with
    # "reserved" occurrences merged in). `semester:` is caller-supplied because the
    # struct itself carries no semester context — the room endpoint always passes
    # `nil` (a room spans many groups); other callers may pass a resolved semester
    # hash or an array of them.
    class OccurrenceWindowSerializer
      def self.call(window, semester: nil)
        new(window, semester: semester).call
      end

      def initialize(window, semester: nil)
        @window = window
        @semester = semester
      end

      def call
        {
          meta: {
            resolved_at: APIGeteway::Calendar::Clock.now.iso8601,
            anchor_date: fmt_date(window.anchor_date),
            timezone: "Europe/Moscow",
            window: {
              start_date: fmt_date(window.start_date),
              end_date: fmt_date(window.end_date)
            },
            weeks: window.weeks.map { |w| serialize_week(w) },
            semester: semester
          },
          occurrences: window.occurrences.map { |o| serialize_occurrence(o) },
          transfers: window.transfers.map { |t| serialize_transfer(t) },
          holidays: window.holidays.map { |h| serialize_holiday(h) }
        }
      end

      private

      attr_reader :window, :semester

      def serialize_week(w)
        {
          start_date: fmt_date(w[:start_date]),
          end_date: fmt_date(w[:end_date]),
          parity: w[:parity],
          iso_week: w[:iso_week],
          is_current: w[:is_current]
        }
      end

      def serialize_occurrence(o)
        {
          id: o.id,
          day_of_week: o.day_of_week,
          specific_date: fmt_date(o.specific_date),
          subgroup_number: o.subgroup_number,
          status: o.status,
          is_manual_change: o.is_manual_change,
          time_slot_id: o.time_slot_id,
          time_slot_start_time: fmt_time(o.time_slot_start_time),
          time_slot_end_time: fmt_time(o.time_slot_end_time),
          week_type_id: o.week_type_id,
          week_type_name: o.week_type_name,
          room_id: o.room_id,
          room_name: o.room_name,
          room_number: o.room_number,
          additional_rooms: o.additional_rooms || [],
          subject_id: o.subject_id,
          subject_name: o.subject_name,
          subject_short_name: o.subject_short_name,
          group_id: o.group_id,
          group_year_of_admission: fmt_date(o.group_year_of_admission),
          group_semester_id: o.group_semester_id,
          course: o.course,
          kafedra_id: o.kafedra_id,
          kafedra_name: o.kafedra_name,
          activity_type_id: o.activity_type_id,
          activity_type_name: o.activity_type_name,
          teachers: o.teachers,
          speciality_name: o.speciality_name,
          group_display_name: o.group_display_name,
          date: fmt_date(o.date),
          state: o.state,
          original_date: fmt_date(o.original_date),
          transfer_id: o.transfer_id,
          transfer_reason: o.transfer_reason,
          holiday_id: o.holiday_id,
          source_transfer_id: o.source_transfer_id
        }
      end

      def serialize_transfer(t)
        {
          id: t.id,
          schedule_event_id: t.schedule_event_id,
          transfer_type: t.transfer_type,
          original_date: fmt_date(t.original_date),
          new_date: fmt_date(t.new_date),
          new_time_slot_id: t.new_time_slot_id,
          new_room_id: t.new_room_id,
          reason: t.reason,
          cancelled_at_destination: t.cancelled_at_destination,
          assignment_history: t.assignment_history || [],
          subject_name: t.subject_name,
          subject_short_name: t.subject_short_name,
          activity_type_name: t.activity_type_name,
          group_display_name: t.group_display_name,
          room_name: t.room_name,
          room_number: t.room_number,
          time_slot_start_time: fmt_time(t.time_slot_start_time),
          time_slot_end_time: fmt_time(t.time_slot_end_time),
          teachers: t.teachers
        }
      end

      def serialize_holiday(h)
        { date: fmt_date(h[:date]), name: h[:name] }
      end

      def fmt_date(value)
        return nil if value.nil?
        return value if value.is_a?(String)

        value.respond_to?(:strftime) ? value.strftime("%Y-%m-%d") : value.to_s
      end

      def fmt_time(value)
        return nil if value.nil?
        return value if value.is_a?(String)

        value.respond_to?(:strftime) ? value.strftime("%H:%M:%S") : value.to_s
      end
    end
  end
end
