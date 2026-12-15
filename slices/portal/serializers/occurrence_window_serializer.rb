# frozen_string_literal: true

module Portal
  module Serializers
    # Plain-JSON (NOT JSON:API — design decision D6) serializer for
    # APIGeteway::Queries::OccurrenceWindow. The response
    # carries `meta` plus three parallel collections (occurrences/transfers/
    # holidays); JSON:API would force the latter two into `meta`.
    #
    # `semester` (a single APIGeteway::Queries::SemesterContext or nil) and
    # `semesters` (an Array of them) are mutually exclusive: pass `semesters`
    # for the teacher endpoint (a teacher can span group-semesters with
    # different windows, so there is no single semester — meta gets a
    # `semesters` array instead of a `semester` key); leave it nil everywhere
    # else, where `semester` is either a single context or null (kafedra: D7 —
    # always null, no single kafedra-level semester).
    class OccurrenceWindowSerializer
      class << self
        def call(window, semester: nil, semesters: nil)
          {
            meta: meta_for(window, semester: semester, semesters: semesters),
            occurrences: window.occurrences.map { |o| occurrence_hash(o) },
            transfers: window.transfers.map { |t| transfer_hash(t) },
            holidays: window.holidays.map { |h| holiday_hash(h) }
          }.to_json
        end

        private

        def meta_for(window, semester:, semesters:)
          meta = {
            resolved_at: APIGeteway::Calendar::Clock.now.iso8601,
            anchor_date: window.anchor_date.to_s,
            timezone: "Europe/Moscow",
            window: { start_date: window.start_date.to_s, end_date: window.end_date.to_s },
            weeks: window.weeks.map { |w| week_hash(w) }
          }

          if semesters
            meta[:semesters] = semesters.map { |s| semester_hash(s) }
          else
            meta[:semester] = semester ? semester_hash(semester) : nil
          end

          meta
        end

        def week_hash(w)
          {
            start_date: w[:start_date].to_s,
            end_date: w[:end_date].to_s,
            parity: w[:parity],
            iso_week: w[:iso_week],
            is_current: w[:is_current]
          }
        end

        def semester_hash(ctx)
          {
            group_semester_id: ctx.group_semester_id,
            semester_id: ctx.semester_id,
            number: ctx.semester_number,
            label: ctx.label,
            start_date: ctx.start_date.to_s,
            end_date: ctx.end_date.to_s,
            period_kind: ctx.period_kind
          }
        end

        # Same public field set as Portal::Serializers::ScheduleGridRowSerializer
        # (internal ids — room_id/subject_id/kafedra_id/activity_type_id — stay
        # omitted), plus the calendar-placement fields added by
        # APIGeteway::Queries::Occurrence.
        def occurrence_hash(o)
          {
            date: o.date&.to_s,
            state: o.state,
            day_of_week: o.day_of_week,
            specific_date: o.specific_date&.to_s,
            subgroup_number: o.subgroup_number,
            status: o.status,
            time_slot_start_time: fmt_time(o.time_slot_start_time),
            time_slot_end_time: fmt_time(o.time_slot_end_time),
            week_type_name: o.week_type_name,
            room_name: o.room_name,
            room_number: o.room_number,
            additional_rooms: o.additional_rooms || [],
            subject_name: o.subject_name,
            subject_short_name: o.subject_short_name,
            activity_type_name: o.activity_type_name,
            group_semester_id: o.group_semester_id,
            group_display_name: o.group_display_name,
            course: o.course,
            speciality_name: o.speciality_name,
            kafedra_name: o.kafedra_name,
            teachers: o.teachers,
            original_date: o.original_date&.to_s,
            transfer_id: o.transfer_id,
            transfer_reason: o.transfer_reason,
            holiday_id: o.holiday_id,
            source_transfer_id: o.source_transfer_id
          }
        end

        def transfer_hash(t)
          {
            id: t.id,
            transfer_type: t.transfer_type,
            original_date: t.original_date&.to_s,
            new_date: t.new_date&.to_s,
            reason: t.reason,
          cancelled_at_destination: t.cancelled_at_destination,
            subject_name: t.subject_name,
            activity_type_name: t.activity_type_name,
            group_display_name: t.group_display_name,
            room_name: t.room_name,
            room_number: t.room_number,
            time_slot_start_time: fmt_time(t.time_slot_start_time),
            time_slot_end_time: fmt_time(t.time_slot_end_time),
            teachers: t.teachers
          }
        end

        # time_slots columns are stored as timestamps, so the raw value carries a
        # meaningless date component ("2026-06-27 08:30:00 +0000"). Clients only ever
        # want the time of day.
        def fmt_time(value)
          value.respond_to?(:strftime) ? value.strftime("%H:%M:%S") : value&.to_s
        end

        def holiday_hash(h)
          { date: h[:date].to_s, name: h[:name] }
        end
      end
    end
  end
end
