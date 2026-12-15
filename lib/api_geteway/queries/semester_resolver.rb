# frozen_string_literal: true

require "api_geteway/queries/schedule_presence"

module APIGeteway
  module Queries
    SemesterContext = Struct.new(
      :group_semester_id, :semester_id, :semester_number, :start_year, :end_year,
      :start_date, :end_date, :label, :period_kind,
      keyword_init: true
    )

    # Resolves a calendar date against each group's OWN configured semester window.
    #
    # Per-group semester dates live only in student_group_semester_periods, scoped to
    # period_kind = 'semester' (semesters itself carries no dates — only number,
    # start_year, end_year). A group-semester with no 'semester' period covering the
    # date is excluded, never guessed: missing configuration must be visible, not
    # silently papered over with synthesised dates.
    #
    # Receives a ROM relation (schedule_events) as a constructor argument so that
    # each slice can inject its own slice-local relation — ROM relations are
    # scoped to the slice container and cannot be resolved globally. Also used to
    # construct a SchedulePresence with the same relation, so every listing method
    # here can intersect with "does this group-semester actually have schedule
    # events" without re-deriving that join chain.
    #
    # Aliases used: sgsp = student_group_semester_periods, sgs = student_group_semesters,
    # sg = student_groups, sp = specialities, sem = semesters, cs = curriculum_streams,
    # slr = study_load_requirements, tok = teacher_on_kafedras.
    class SemesterResolver
      SEMESTER_PERIOD_KIND = "semester"

      def initialize(schedule_events)
        @schedule_events = schedule_events
        @db = schedule_events.dataset.naked.db
      end

      # Dataset (not .all — usable as a subquery) of student_group_semesters.id whose
      # 'semester' period covers `date`.
      def active_group_semester_ids(date)
        d = to_date(date)
        db[:student_group_semester_periods]
          .where(period_kind: SEMESTER_PERIOD_KIND)
          .where(Sequel.lit("? BETWEEN start_date AND end_date", d))
          .select(:student_group_semester_id)
      end

      # Which SPECIAL period each date falls in, for one group-semester.
      # Returns { Date => period_kind } covering only dates inside a lecture
      # week / credit week / exam session; ordinary dates are absent.
      #
      # Loaded once per window rather than probed per date: the caller expands
      # a 14-day range and would otherwise issue one query per day.
      #
      # Special periods are allowed to overlap the 'semester' period — a session
      # sits inside the semester, not beside it — so 'semester' is excluded here
      # and the more specific kind always wins.
      def special_periods_for(group_semester_id:, from:, to:)
        from_date = to_date(from)
        to_date_val = to_date(to)

        # Ruby helpers must be resolved BEFORE the query: inside a `where { }` block
        # Sequel evaluates against a VirtualRow, which compiles any unknown method
        # call into an SQL function — `to_date(...)` became SQL to_date() and blew up.
        rows = db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_id.to_i)
          .where(period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
          .where(Sequel.lit("start_date <= ? AND end_date >= ?", to_date_val, from_date))
          .select(:period_kind, :start_date, :end_date)
          .all

        rows.each_with_object({}) do |row, acc|
          (row[:start_date]..row[:end_date]).each do |date|
            acc[date] = row[:period_kind] if date >= from_date && date <= to_date_val
          end
        end
      end

      # The dated range of one period kind for a group-semester, or nil.
      # Used by the notice report and the builder's period buttons.
      def period_range(group_semester_id:, period_kind:)
        row = db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_id.to_i, period_kind: period_kind.to_s)
          .select(:period_kind, :start_date, :end_date)
          .first
        return nil unless row

        { period_kind: row[:period_kind], start_date: row[:start_date], end_date: row[:end_date] }
      end

      # Every configured period for a group-semester, ordered by start date —
      # backs the builder's period buttons.
      def periods_for(group_semester_id:)
        db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_id.to_i)
          .order(:start_date)
          .select(:id, :period_kind, :start_date, :end_date)
          .all
      end

      # Which SPECIAL period_kind (lecture_week/credit_week/exam_session) is
      # active, for a batch of group-semesters, on a single date — one query
      # regardless of how many ids are passed. An id with no covering special
      # period is absent from the result; callers treat a missing key as the
      # ordinary "semester" kind.
      def special_period_kinds_for(group_semester_ids:, date:)
        return {} if group_semester_ids.empty?

        d = to_date(date)
        db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_ids.map(&:to_i))
          .where(period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
          .where(Sequel.lit("start_date <= ? AND end_date >= ?", d, d))
          .select(:student_group_semester_id, :period_kind)
          .all
          .each_with_object({}) { |row, acc| acc[row[:student_group_semester_id]] = row[:period_kind] }
      end

      # SemesterContext for one group-semester on `date`, or nil when it has no
      # 'semester' period covering that date.
      def resolve_group_semester(group_semester_id:, date:)
        d = to_date(date)
        row = db[:student_group_semester_periods]
          .join(Sequel[:student_group_semesters].as(:sgs),
                Sequel[:sgs][:id] => Sequel[:student_group_semester_periods][:student_group_semester_id])
          .join(Sequel[:semesters].as(:sem), Sequel[:sem][:id] => Sequel[:sgs][:semester_id])
          .where(Sequel[:student_group_semester_periods][:period_kind] => SEMESTER_PERIOD_KIND)
          .where(Sequel[:student_group_semester_periods][:student_group_semester_id] => group_semester_id.to_i)
          .where(Sequel.lit(
            "? BETWEEN student_group_semester_periods.start_date AND student_group_semester_periods.end_date", d
          ))
          .select(
            Sequel[:sgs][:id].as(:group_semester_id),
            Sequel[:sgs][:semester_id],
            Sequel[:sem][:number].as(:semester_number),
            Sequel[:sem][:start_year],
            Sequel[:sem][:end_year],
            Sequel[:student_group_semester_periods][:start_date],
            Sequel[:student_group_semester_periods][:end_date]
          )
          .first
        return nil unless row

        kind = special_period_kinds_for(group_semester_ids: [row[:group_semester_id]], date: d)[row[:group_semester_id]] ||
               SEMESTER_PERIOD_KIND
        build_context(row, period_kind: kind)
      end

      # Groups in the faculty whose 'semester' period covers `date`, restricted to
      # group-semesters that actually have schedule events. Ordered by course, then
      # speciality name.
      def active_for_faculty(faculty_id:, date:)
        d = to_date(date)
        scheduled_ids = schedule_presence.group_semester_ids

        rows = db[:student_group_semester_periods]
          .join(Sequel[:student_group_semesters].as(:sgs),
                Sequel[:sgs][:id] => Sequel[:student_group_semester_periods][:student_group_semester_id])
          .join(Sequel[:student_groups].as(:sg), Sequel[:sg][:id] => Sequel[:sgs][:group_id])
          .join(Sequel[:specialities].as(:sp), Sequel[:sp][:id] => Sequel[:sg][:speciality_id])
          .join(Sequel[:semesters].as(:sem), Sequel[:sem][:id] => Sequel[:sgs][:semester_id])
          .where(Sequel[:student_group_semester_periods][:period_kind] => SEMESTER_PERIOD_KIND)
          .where(Sequel.lit(
            "? BETWEEN student_group_semester_periods.start_date AND student_group_semester_periods.end_date", d
          ))
          .where(Sequel[:sp][:faculty_id] => faculty_id.to_i)
          .where(Sequel[:sgs][:id] => scheduled_ids)
          .where(Sequel.lit(
            "(sem.start_year - EXTRACT(year FROM sg.year_of_admission)::int + 1) " \
            "BETWEEN 1 AND sp.duration_of_study"
          ))
          .select(
            Sequel[:sgs][:id].as(:group_semester_id),
            Sequel[:sg][:id].as(:group_id),
            Sequel.lit("(sem.start_year - EXTRACT(year FROM sg.year_of_admission)::int + 1)::int").as(:course),
            Sequel[:sp][:name].as(:speciality_name),
            Sequel[:sp][:duration_of_study],
            Sequel[:sgs][:students_now],
            Sequel[:sg][:year_of_admission],
            Sequel[:sg][:funding_basis],
            Sequel[:sgs][:semester_id],
            Sequel[:sem][:number].as(:semester_number),
            Sequel[:sem][:start_year],
            Sequel[:sem][:end_year],
            Sequel[:student_group_semester_periods][:start_date],
            Sequel[:student_group_semester_periods][:end_date]
          )
          .order(Sequel.lit("course"), Sequel[:sp][:name])
          .all

        kinds = special_period_kinds_for(group_semester_ids: rows.map { |r| r[:group_semester_id] }, date: d)
        rows.map { |row| build_faculty_row(row, kinds) }
      end

      # group_semester_ids where this teacher has at least one schedule event and the
      # group-semester's 'semester' period covers `date`.
      def active_for_teacher(teacher_id:, date:)
        d = to_date(date)
        scheduled_ids = schedule_presence.group_semester_ids

        db[:event_teachers]
          .join(Sequel[:teacher_on_kafedras].as(:tok),
                Sequel[:tok][:id] => Sequel[:event_teachers][:teacher_on_kafedra_id])
          .join(Sequel[:schedule_events].as(:se), Sequel[:se][:id] => Sequel[:event_teachers][:event_id])
          .join(Sequel[:study_load_requirements].as(:slr), Sequel[:slr][:id] => Sequel[:se][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs), Sequel[:cs][:id] => Sequel[:slr][:stream_id])
          .join(Sequel[:student_group_semester_periods].as(:sgsp),
                Sequel[:sgsp][:student_group_semester_id] => Sequel[:cs][:group_semester_id])
          .where(Sequel[:tok][:teacher_id] => teacher_id.to_i)
          .where(Sequel[:sgsp][:period_kind] => SEMESTER_PERIOD_KIND)
          .where(Sequel.lit("? BETWEEN sgsp.start_date AND sgsp.end_date", d))
          .where(Sequel[:cs][:group_semester_id] => scheduled_ids)
          .distinct
          .select_map(Sequel[:cs][:group_semester_id])
      end

      # group_semester_ids taught by the kafedra with schedule events whose
      # 'semester' period covers `date`.
      def active_for_kafedra(kafedra_id:, date:)
        d = to_date(date)
        scheduled_ids = schedule_presence.group_semester_ids

        db[:curriculum_streams]
          .join(Sequel[:student_group_semester_periods].as(:sgsp),
                Sequel[:sgsp][:student_group_semester_id] => Sequel[:curriculum_streams][:group_semester_id])
          .where(Sequel[:curriculum_streams][:kafedra_id] => kafedra_id.to_i)
          .where(Sequel[:sgsp][:period_kind] => SEMESTER_PERIOD_KIND)
          .where(Sequel.lit("? BETWEEN sgsp.start_date AND sgsp.end_date", d))
          .where(Sequel[:curriculum_streams][:group_semester_id] => scheduled_ids)
          .distinct
          .select_map(Sequel[:curriculum_streams][:group_semester_id])
      end

      private

      attr_reader :db

      def schedule_presence
        @schedule_presence ||= APIGeteway::Queries::SchedulePresence.new(@schedule_events)
      end

      def to_date(value)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      end

      def build_context(row, period_kind:)
        SemesterContext.new(
          group_semester_id: row[:group_semester_id],
          semester_id: row[:semester_id],
          semester_number: row[:semester_number],
          start_year: row[:start_year],
          end_year: row[:end_year],
          start_date: row[:start_date],
          end_date: row[:end_date],
          label: "#{row[:semester_number]} семестр #{row[:start_year]}/#{row[:end_year]}",
          period_kind: period_kind
        )
      end

      def build_faculty_row(row, kinds)
        {
          group_semester_id: row[:group_semester_id],
          group_id: row[:group_id],
          course: row[:course],
          speciality_name: row[:speciality_name],
          duration_of_study: row[:duration_of_study],
          students_now: row[:students_now],
          year_of_admission: row[:year_of_admission],
          funding_basis: row[:funding_basis],
          semester: build_context(row, period_kind: kinds[row[:group_semester_id]] || SEMESTER_PERIOD_KIND)
        }
      end
    end
  end
end
