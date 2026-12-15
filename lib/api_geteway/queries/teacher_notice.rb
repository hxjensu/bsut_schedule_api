# frozen_string_literal: true

require "api_geteway/queries/semester_resolver"
require "api_geteway/queries/schedule_occurrences"
require "api_geteway/week_parity"

module APIGeteway
  module Queries
    # One row of the teacher notice ("Извещение") report — a single class
    # occurrence, already merged across every group taught jointly in that class
    # (the "stream" case — see TeacherNotice#build_rows).
    NoticeRow = Struct.new(
      :date, :weekday, :time_slot_start_time, :time_slot_end_time, :call_number,
      :groups, :activity_type_name, :subject_name, :rooms,
      keyword_init: true
    )

    # `rows` is empty (with all *_date/semester_* fields nil, teacher still
    # populated) when none of the teacher's group-semesters have `period_kind`
    # configured — a configuration gap in student_group_semester_periods, not an
    # error, so this is a normal 200 response, never raised.
    NoticeReport = Struct.new(
      :teacher, :period_kind, :period_label, :start_date, :end_date,
      :semester_id, :semester_number, :semester_start_year, :semester_end_year,
      :rows,
      keyword_init: true
    )

    PERIOD_LABELS = {
      "semester"     => "Учебный семестр",
      "lecture_week" => "Лекционная неделя",
      "credit_week"  => "Зачётная неделя",
      "exam_session" => "Экзаменационная сессия"
    }.freeze

    # Builds the teacher notice report: every class a teacher must actually teach
    # within one calendar period (semester / lecture_week / credit_week /
    # exam_session) of one semester, across however many student groups they are
    # assigned to.
    #
    # Receives a ROM relation (schedule_events) as a constructor argument, matching
    # the SemesterResolver / ScheduleOccurrences precedent (lib/api_geteway/
    # queries/*.rb): ROM relations are scoped to the slice container and cannot be
    # resolved globally.
    class TeacherNotice
      def initialize(schedule_events)
        @schedule_events = schedule_events
        @db = schedule_events.dataset.naked.db
        @resolver = APIGeteway::Queries::SemesterResolver.new(schedule_events)
        @occurrences_query = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
      end

      def call(teacher_id:, semester_id:, period_kind:)
        tid = teacher_id.to_i
        sid = semester_id.to_i

        teacher  = fetch_teacher(tid)
        semester = fetch_semester(sid)
        group_semester_ids = group_semester_ids_for(teacher_id: tid, semester_id: sid)
        range = union_period_range(group_semester_ids, period_kind)

        rows = range ? build_rows(teacher_id: tid, group_semester_ids: group_semester_ids, range: range) : []

        NoticeReport.new(
          teacher: teacher,
          period_kind: period_kind,
          period_label: PERIOD_LABELS.fetch(period_kind, period_kind),
          start_date: range&.fetch(:start_date),
          end_date: range&.fetch(:end_date),
          semester_id: sid,
          semester_number: semester&.fetch(:number),
          semester_start_year: semester&.fetch(:start_year),
          semester_end_year: semester&.fetch(:end_year),
          rows: rows
        )
      end

      private

      attr_reader :db, :resolver, :occurrences_query

      def fetch_teacher(teacher_id)
        db[:teachers].where(id: teacher_id).select(:id, :last_name, :first_name, :middle_name).first
      end

      def fetch_semester(semester_id)
        db[:semesters].where(id: semester_id).select(:id, :number, :start_year, :end_year).first
      end

      # Use teaching assignments as the source of the teacher's academic context.
      # This preserves configured period dates before any schedule event has been
      # placed for a newly assigned teacher. Event teachers are included as well:
      # an additional teacher can be attached directly to an event without owning
      # the underlying load assignment.
      def group_semester_ids_for(teacher_id:, semester_id:)
        (assigned_group_semester_ids(teacher_id:, semester_id:) |
          scheduled_group_semester_ids(teacher_id:, semester_id:))
      end

      def assigned_group_semester_ids(teacher_id:, semester_id:)
        db[:teaching_assignments]
          .join(Sequel[:teacher_on_kafedras].as(:tok),
                Sequel[:tok][:id] => Sequel[:teaching_assignments][:teacher_on_kafedra_id])
          .join(Sequel[:study_load_requirements].as(:slr),
                Sequel[:slr][:id] => Sequel[:teaching_assignments][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs), Sequel[:cs][:id] => Sequel[:slr][:stream_id])
          .join(Sequel[:student_group_semesters].as(:sgs), Sequel[:sgs][:id] => Sequel[:cs][:group_semester_id])
          .where(Sequel[:tok][:teacher_id] => teacher_id)
          .where(Sequel[:sgs][:semester_id] => semester_id)
          .distinct
          .select_map(Sequel[:sgs][:id])
      end

      def scheduled_group_semester_ids(teacher_id:, semester_id:)
        db[:event_teachers]
          .join(Sequel[:teacher_on_kafedras].as(:tok),
                Sequel[:tok][:id] => Sequel[:event_teachers][:teacher_on_kafedra_id])
          .join(Sequel[:schedule_events].as(:se), Sequel[:se][:id] => Sequel[:event_teachers][:event_id])
          .join(Sequel[:study_load_requirements].as(:slr), Sequel[:slr][:id] => Sequel[:se][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs), Sequel[:cs][:id] => Sequel[:slr][:stream_id])
          .join(Sequel[:student_group_semesters].as(:sgs), Sequel[:sgs][:id] => Sequel[:cs][:group_semester_id])
          .where(Sequel[:tok][:teacher_id] => teacher_id)
          .where(Sequel[:sgs][:semester_id] => semester_id)
          .distinct
          .select_map(Sequel[:sgs][:id])
      end

      # Union of period_range across every group-semester: min(start_date) ..
      # max(end_date). nil when NONE of the teacher's group-semesters have this
      # period configured (periods are per-group, so a teacher spanning several
      # groups can have several ranges to union).
      def union_period_range(group_semester_ids, period_kind)
        ranges = group_semester_ids.filter_map do |gsid|
          resolver.period_range(group_semester_id: gsid, period_kind: period_kind)
        end
        return nil if ranges.empty?

        { start_date: ranges.map { |r| r[:start_date] }.min, end_date: ranges.map { |r| r[:end_date] }.max }
      end

      # ScheduleOccurrences#for_teacher(teacher_id:, anchor:, group_semester_ids:,
      # weeks:) expands a WEEK-ALIGNED window (APIGeteway::WeekParity.window: from
      # the Monday of anchor's week, `weeks` full weeks forward) — it has no
      # from/to range parameter. The period range here is arbitrary (not
      # week-aligned), so: anchor on the range's own start_date, compute enough
      # weeks for the window's end to reach past end_date, call #for_teacher, then
      # filter the returned occurrences down to the exact [start_date, end_date]
      # range (dropping the extra days the week-alignment pulled in on both ends).
      def build_rows(teacher_id:, group_semester_ids:, range:)
        start_date = range[:start_date]
        end_date   = range[:end_date]

        anchor     = start_date
        week_start = APIGeteway::WeekParity.week_start(anchor)
        weeks      = (((end_date - week_start).to_i) / 7) + 1

        window = occurrences_query.for_teacher(
          teacher_id: teacher_id, anchor: anchor, group_semester_ids: group_semester_ids, weeks: weeks
        )

        # Drop cancelled occurrences — a cancelled class is not something the
        # teacher must actually teach. "moved_in" occurrences are kept at their
        # new (post-transfer) date, which is already what `o.date` holds.
        occurrences = window.occurrences.select do |o|
          o.state != "cancelled" && o.date >= start_date && o.date <= end_date
        end

        call_numbers_by_time_slot = db[:time_slots].select_hash(:id, :call_number)

        # Several schedule_events rows (one per group's own curriculum_stream) can
        # represent the SAME joint class taught to several groups at once (a
        # "stream" / поток). They share date, time slot, subject, activity type
        # and room but differ in schedule_event id and group — merge them into one
        # NoticeRow whose `groups` column lists every group.
        grouped = occurrences.group_by do |o|
          [o.date, o.time_slot_id, o.subject_id, o.activity_type_id, o.room_id]
        end

        rows = grouped.map do |(date, time_slot_id, _subject_id, _activity_type_id, _room_id), occs|
          first = occs.first
          NoticeRow.new(
            date: date,
            weekday: APIGeteway::WeekParity.day_of_week(date),
            time_slot_start_time: first.time_slot_start_time,
            time_slot_end_time: first.time_slot_end_time,
            call_number: call_numbers_by_time_slot[time_slot_id],
            groups: occs.map(&:group_display_name).compact.uniq.sort,
            activity_type_name: first.activity_type_name,
            subject_name: first.subject_name,
            rooms: room_names(first)
          )
        end

        rows.sort_by { |r| [r.date, r.time_slot_start_time.to_s] }
      end

      # Primary room first, then event_rooms (`additional_rooms`, an array of
      # {"id","name","number"} hashes — see ScheduleGrid#rows_from). Formatted the
      # same way as the frontend's own `formatRoom` (apps/frontend/src/features/
      # admin/formatters.ts): room number wins when present, else the room name.
      def room_names(occ)
        names = [display_room(occ.room_name, occ.room_number)]
        Array(occ.additional_rooms).each { |r| names << display_room(r["name"], r["number"]) }
        names.compact
      end

      def display_room(name, number)
        return nil if name.nil? && number.to_s.strip == ""

        number.to_s.strip != "" ? "Ауд. #{number}" : name
      end
    end
  end
end
