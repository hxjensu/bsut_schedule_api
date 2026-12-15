# frozen_string_literal: true

require "api_geteway/week_parity"
require "api_geteway/queries/schedule_grid"
require "set"
require "api_geteway/queries/dated_assignments"

module APIGeteway
  module Queries
    # One calendar occurrence of a schedule_events template, resolved onto an actual
    # date. Mirrors every field of ScheduleGridRow (see schedule_grid.rb) so a caller
    # can render an Occurrence exactly like a grid row, then adds the fields needed to
    # place it on a real calendar and show what happened to it.
    Occurrence = Struct.new(
      :id, :day_of_week, :specific_date, :subgroup_number, :status, :is_manual_change,
      :time_slot_id, :time_slot_start_time, :time_slot_end_time,
      :week_type_id, :week_type_name,
      :room_id, :room_name, :room_number,
      :subject_id, :subject_name, :subject_short_name,
      :group_id, :group_year_of_admission, :group_semester_id, :course,
      :kafedra_id, :kafedra_name,
      :activity_type_id, :activity_type_name,
      :teachers,
      :speciality_name,
      :group_display_name,
      :additional_rooms, # rooms beyond the primary one (event_rooms)
      :date,             # Date this occurrence actually happens on
      :state,            # "scheduled" | "moved_in" | "cancelled" | "reserved"
      :original_date,    # Date, set only when state == "moved_in"
      :transfer_id,      # Integer, set when state != "scheduled"
      :transfer_reason,  # String
      :holiday_id, :source_transfer_id,
      keyword_init: true
    )

    # A standalone "what changed" entry, built from one event_transfers row, enriched
    # with its parent template's descriptive fields so the frontend can render a
    # changes panel without a second round trip.
    TransferNotice = Struct.new(
      :id, :schedule_event_id, :transfer_type, :original_date, :new_date,
      :new_time_slot_id, :new_room_id, :reason, :cancelled_at_destination, :assignment_history,
      :subject_name, :subject_short_name, :activity_type_name,
      :group_display_name, :room_name, :room_number,
      :time_slot_start_time, :time_slot_end_time, :teachers,
      keyword_init: true
    )

    OccurrenceWindow = Struct.new(
      :anchor_date, :start_date, :end_date, :weeks,
      :occurrences, :transfers, :holidays, keyword_init: true
    )

    # Expands schedule_events recurrence templates into real calendar occurrences over
    # a date window, applying event_transfers (moves/cancellations), holidays and
    # weekday_transfers overlays.
    #
    # Receives a ROM relation (schedule_events) as a constructor argument, matching the
    # ScheduleGrid / SchedulePresence / SemesterResolver precedent — ROM relations are
    # scoped to the slice container and cannot be resolved globally. Builds its own
    # ScheduleGrid to source the recurrence templates rather than duplicating the
    # 15-join grid query.
    class ScheduleOccurrences
      def initialize(schedule_events)
        @schedule_events = schedule_events
        @db = schedule_events.dataset.naked.db
        @grid = APIGeteway::Queries::ScheduleGrid.new(schedule_events)
      end

      # Occurrence window for one student-group-semester.
      def for_group_semester(group_semester_id:, anchor:, weeks: 2)
        for_group_semesters(group_semester_ids: [group_semester_id], anchor: anchor, weeks: weeks)
      end

      # Occurrence window for a SET of student-group-semesters (teacher/kafedra callers
      # resolve to a set first via SemesterResolver, then hand the ids in here).
      def for_group_semesters(group_semester_ids:, anchor:, weeks: 2)
        templates = templates_for_group_semesters(group_semester_ids)
        expand(templates: templates, anchor: anchor, weeks: weeks,
               student_group_ids: templates.map(&:group_id).uniq, include_holiday_makeups: true)
      end

      # Expands only selected calendar dates. Used by static analysis to inspect
      # one-off lessons, transfers and special periods without scanning a full term.
      def for_group_semesters_on_dates(group_semester_ids:, dates:, include_holiday_makeups: true)
        selected_dates = Array(dates).map { |date| to_date(date) }.uniq.sort
        return [] if selected_dates.empty?

        templates = templates_for_group_semesters(group_semester_ids)
        window = expand(templates: templates, anchor: selected_dates.first, weeks: 1,
                        from: selected_dates.first, to: selected_dates.last,
                        dates_to_expand: selected_dates,
                        student_group_ids: templates.map(&:group_id).uniq,
                        include_holiday_makeups: include_holiday_makeups)
        window.occurrences
      end

      # Resolve the lessons that would have taken place on a nonworking date.
      # This keeps the source date's parity, special periods and dated changes;
      # only the holiday suppression itself is bypassed.
      def for_holiday_source(group_semester_ids:, date:)
        source_date = to_date(date)
        templates = holiday_source_templates(templates_for_group_semesters(group_semester_ids), source_date)
        expand(templates: templates, anchor: source_date, weeks: 1,
               from: source_date, to: source_date, dates_to_expand: [source_date],
               student_group_ids: templates.map(&:group_id).uniq,
               ignored_holiday_dates: [source_date]).occurrences
      end

      # A global holiday applies to configured teaching periods and explicitly
      # dated lessons. Do not infer an active semester from an academic year:
      # several semesters in that year can contain the same recurring template.
      def holiday_source_group_semester_ids(date:)
        source_date = to_date(date)
        active = db[:student_group_semester_periods]
          .where { start_date <= source_date }.where { end_date >= source_date }
          .select_map(:student_group_semester_id)
        explicit = db[:schedule_events]
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .where(Sequel.|(
            { Sequel[:schedule_events][:specific_date] => source_date },
            { Sequel[:schedule_events][:id] => dated_holiday_event_ids(source_date) }
          )).select_map(Sequel[:curriculum_streams][:group_semester_id])
        (active + explicit).map(&:to_i).uniq
      end

      # Occurrence window restricted to templates this teacher actually teaches.
      # ScheduleGrid#for_teacher_on_day is day-scoped, so instead we gather every
      # template across the teacher's group-semesters and filter in Ruby to rows whose
      # `teachers` JSON array (string-keyed, per ScheduleGridRow#teachers) contains an
      # entry for this teacher id.
      def for_teacher(teacher_id:, anchor:, group_semester_ids:, weeks: 2)
        tid = teacher_id.to_i
        bounds = APIGeteway::WeekParity.window(to_date(anchor), weeks: weeks)
        override_ids = teacher_dated_event_ids(teacher_id: tid, from: bounds[:start_date], to: bounds[:end_date])
        all_templates = (templates_for_group_semesters(group_semester_ids) + grid.for_event_ids(event_ids: override_ids)).uniq(&:id)
        templates = all_templates.select do |row|
          Array(row.teachers).any? { |t| t["id"] == tid } || override_ids.include?(row.id)
        end
        window = expand(templates: templates, anchor: anchor, weeks: weeks,
                        student_group_ids: templates.map(&:group_id).uniq, include_holiday_makeups: true)
        window.occurrences.select! { |occurrence| Array(occurrence.teachers).any? { |teacher| teacher["id"].to_i == tid } }
        window
      end

      def teacher_dated_group_semester_ids(teacher_id:, anchor:, weeks: 2)
        bounds = APIGeteway::WeekParity.window(to_date(anchor), weeks: weeks)
        ids = teacher_dated_event_ids(teacher_id: teacher_id, from: bounds[:start_date], to: bounds[:end_date])
        return [] if ids.empty?

        grid.for_event_ids(event_ids: ids).map(&:group_semester_id).uniq
      end

      def dated_group_semester_ids(anchor:, weeks: 2)
        bounds = APIGeteway::WeekParity.window(to_date(anchor), weeks: weeks)
        ids = db[:event_transfers].where(Sequel.|({ original_date: bounds[:start_date]..bounds[:end_date] },
                                                { new_date: bounds[:start_date]..bounds[:end_date] })).select_map(:schedule_event_id)
        ids.empty? ? [] : grid.for_event_ids(event_ids: ids).map(&:group_semester_id).uniq
      end

      # Occurrence window for a room. When `date:` is given, the window is exactly that
      # single day (start == end == date, weeks holds just that date's descriptor);
      # otherwise the normal current+next week window.
      def for_room(room_id:, anchor:, weeks: 2, date: nil)
        anchor_date = to_date(anchor)

        if date
          d = to_date(date)
          from_date = d
          to_date_val = d
          weeks_descriptor = [
            APIGeteway::WeekParity.week_descriptor(d, current_week_start: APIGeteway::WeekParity.week_start(anchor_date))
          ]
        else
          bounds = APIGeteway::WeekParity.window(anchor_date, weeks: weeks)
          from_date = bounds[:start_date]
          to_date_val = bounds[:end_date]
          weeks_descriptor = bounds[:weeks]
        end

        # Loaded here, before template gathering, and handed to both
        # #templates_for_room (which needs it to compute effective weekdays per date)
        # and #expand (via weekday_transfers_by_date:, so it doesn't re-query the same
        # range a second time).
        weekday_transfers_by_date = weekday_transfers_in_range(from_date, to_date_val)

        templates = templates_for_room(room_id, from_date, to_date_val, weekday_transfers_by_date)
        window = expand(templates: templates, anchor: anchor_date, weeks: weeks,
                        from: from_date, to: to_date_val, weeks_descriptor: weeks_descriptor,
                        weekday_transfers_by_date: weekday_transfers_by_date,
                        student_group_ids: templates.map(&:group_id).uniq, include_holiday_makeups: true)
        target_room = room_id.to_i
        window.occurrences.select! do |occurrence|
          occurrence.room_id.to_i == target_room ||
            Array(occurrence.additional_rooms).any? { |room| (room["id"] || room[:id]).to_i == target_room }
        end
        window
      end

      private

      attr_reader :db, :grid

      # Gathers recurrence templates for a set of group-semesters in one grid query.
      def templates_for_group_semesters(group_semester_ids)
        grid.for_group_semesters(group_semester_ids:)
      end

      def teacher_dated_event_ids(teacher_id:, from:, to:)
        memberships = db[:teacher_on_kafedras].where(teacher_id: teacher_id.to_i).select_map(:id)
        return [] if memberships.empty?

        sources = db[:holidays].where(makeup_date: from..to).select_map(:holiday_date)
        base_events = db[:event_teachers].where(teacher_on_kafedra_id: memberships).select(:event_id)
        db[:event_transfers]
          .where(Sequel.|({ original_date: from..to }, { new_date: from..to }, { new_date: sources }))
          .where(Sequel.|({ schedule_event_id: base_events }, *memberships.map { |id| Sequel.lit("new_teacher_on_kafedra_ids @> ?::jsonb", JSON.generate([id])) }))
          .select_map(:schedule_event_id)
      end

      def dated_holiday_event_ids(date)
        db[:event_transfers].where(transfer_type: "moved", new_date: date)
          .select(:schedule_event_id)
      end

      def holiday_source_templates(templates, date)
        active = db[:student_group_semester_periods]
          .where { start_date <= date }.where { end_date >= date }
          .select_map(:student_group_semester_id).to_set
        dated = dated_holiday_event_ids(date).select_map(:schedule_event_id).to_set
        templates.select { |template| active.include?(template.group_semester_id) || template.specific_date == date || dated.include?(template.id) }
      end

      # Gather the room's own templates and every dated transfer into it. The
      # expansion below resolves actual weekdays, parity and special periods; a
      # parity-filtered pre-query would silently omit lecture/exam-period rows.
      def templates_for_room(room_id, from_date, to_date_val, _weekday_transfers_by_date)
        room_id = room_id.to_i
        room_event_ids = db[:schedule_events].where(Sequel.|(
          { room_id: room_id },
          { id: db[:event_rooms].where(room_id: room_id).select(:event_id) }
        )).select_map(:id)
        makeup_sources = db[:holidays].where(makeup_date: from_date..to_date_val).select_map(:holiday_date)
        moved_event_ids = db[:event_transfers]
          .join(:schedule_events, id: :schedule_event_id)
          .where(Sequel[:event_transfers][:transfer_type] => "moved")
          .where(Sequel.|({ Sequel[:event_transfers][:new_date] => from_date..to_date_val },
                          { Sequel[:event_transfers][:new_date] => makeup_sources }))
          .where(Sequel.|(
            Sequel.lit("event_transfers.new_room_ids @> ?::jsonb", JSON.generate([room_id])),
            { Sequel[:event_transfers][:new_room_id] => room_id },
            { Sequel[:event_transfers][:new_room_id] => nil, Sequel[:schedule_events][:room_id] => room_id },
            { Sequel[:schedule_events][:id] => db[:event_rooms].where(room_id: room_id).select(:event_id) }
          )).select_map(Sequel[:schedule_events][:id])
        grid.for_event_ids(event_ids: room_event_ids + moved_event_ids)
      end

      def weekday_transfers_in_range(from_date, to_date_val)
        db[:weekday_transfers]
          .where(transfer_date: from_date..to_date_val)
          .all
          .group_by { |wt| wt[:transfer_date] }
      end

      # Shared expansion algorithm. `from`/`to` override the anchor+weeks window —
      # used only by the room single-date mode, where the caller already had to know
      # the date range up front to gather per-date templates. `weekday_transfers_by_date`
      # lets #for_room hand in the range it already loaded for template gathering
      # instead of this method querying the same range a second time.
      def expand(templates:, anchor:, weeks:, from: nil, to: nil, weeks_descriptor: nil,
                 dates_to_expand: nil,
                 student_group_ids: nil, weekday_transfers_by_date: nil, ignored_holiday_dates: [],
                 include_holiday_makeups: false)
        anchor_date = to_date(anchor)

        if from && to
          from_date = to_date(from)
          to_date_val = to_date(to)
          weeks_arr = weeks_descriptor || [
            APIGeteway::WeekParity.week_descriptor(from_date, current_week_start: APIGeteway::WeekParity.week_start(anchor_date))
          ]
        else
          bounds = APIGeteway::WeekParity.window(anchor_date, weeks: weeks)
          from_date = bounds[:start_date]
          to_date_val = bounds[:end_date]
          weeks_arr = bounds[:weeks]
        end

        group_ids = student_group_ids || templates.map(&:group_id).uniq

        if templates.empty?
          return OccurrenceWindow.new(
            anchor_date: anchor_date, start_date: from_date, end_date: to_date_val, weeks: weeks_arr,
            occurrences: [], transfers: [], holidays: holidays_in_range(from_date, to_date_val)
          )
        end

        templates_by_id = templates.each_with_object({}) { |t, h| h[t.id] = t }
        template_ids = templates_by_id.keys

        # STEP 1 — load every overlay ONCE for the whole range. Never query inside the
        # per-date loop below.
        holidays_by_date = holidays_hash_in_range(from_date, to_date_val)
        makeup_source_dates = db[:holidays].where(holiday_date: from_date..to_date_val)
          .exclude(makeup_date: nil).select_map(:holiday_date).to_set
        weekday_transfers_by_date ||= weekday_transfers_in_range(from_date, to_date_val)

        # The `OR new_date BETWEEN` half is LOAD-BEARING: an occurrence moved INTO this
        # window from an original_date OUTSIDE it would otherwise never be fetched here
        # and would silently vanish from the calendar (there is no other query that
        # would surface it).
        event_transfers = db[:event_transfers]
          .where(schedule_event_id: template_ids)
          .where(
            Sequel.|(
              { original_date: from_date..to_date_val },
              { new_date: from_date..to_date_val }
            )
          )
          .all

        # week_type_id -> code lookup exists because ScheduleGridRow carries
        # `week_type_name` (for display) but NOT the `code` ('even'/'odd'/'both') that
        # APIGeteway::WeekParity.codes_for actually compares against. Matching on the
        # name would silently break the moment a week type's display name changes.
        week_type_codes_by_id = db[:week_types].select_hash(:id, :code)
        time_slots_by_id = db[:time_slots].select(:id, :start_time, :end_time).to_hash(:id)
        rooms_by_id = db[:rooms].select(:id, :name, :number).to_hash(:id)
        override_teacher_ids = event_transfers.flat_map { |transfer| DatedAssignments.array(transfer[:new_teacher_on_kafedra_ids]) }.uniq
        teachers_by_membership = DatedAssignments.new(@schedule_events).teachers(ids: override_teacher_ids)
          .to_h { |teacher| [teacher["teacher_on_kafedra_id"], teacher] }

        # STEP 2 — per date, build the candidate occurrence set. Keyed on
        # [schedule_event_id, date] so STEP 3 can look transfers up directly.
        occurrences = {}

        # Which special period (lecture week / credit week / exam session) each date
        # falls in, per group-semester. Inside one, that period's own schedule
        # REPLACES the ordinary parity schedule — see WeekParity.codes_for_period.
        special_periods = special_periods_by_group(templates, from_date, to_date_val)

        (dates_to_expand || (from_date..to_date_val)).each do |d|
          transfers_today = weekday_transfers_by_date[d] || []

          templates.each do |t|
            if holidays_by_date.key?(d) && !ignored_holiday_dates.include?(d) &&
               (makeup_source_dates.include?(d) || !weekday_transfer_applies?(t.group_id, transfers_today))
              next
            end

            matches =
              if t.specific_date
                t.specific_date == d
              else
                eff_weekday = effective_weekday(d, t.group_id, group_ids, transfers_today)
                code = week_type_codes_by_id[t.week_type_id]
                # Period is resolved per group-semester, not per date globally: a
                # teacher or kafedra window spans groups whose sessions differ, so
                # one group can be in exams while another is in ordinary weeks.
                period_kind = special_periods.dig(t.group_semester_id, d)
                active = APIGeteway::WeekParity.codes_for_period(d, period_kind)
                t.day_of_week == eff_weekday && active.include?(code)
              end
            next unless matches

            occurrences[[t.id, d]] = occurrence_from_template(t, date: d, state: "scheduled")
          end
        end

        # STEP 3 — apply transfers. This cannot be folded into STEP 2's SQL/matching:
        # a 'moved' transfer relocates an occurrence onto a date the template's own
        # weekday/parity/specific_date predicate never matches (that's the whole point
        # of moving it), so no single predicate produces the correct set — the move has
        # to be applied as a second pass keyed on (schedule_event_id, date).
        event_transfers.each do |tr|
          next unless tr[:transfer_type] == "cancelled"

          key = [tr[:schedule_event_id], tr[:original_date]]
          occ = occurrences[key]
          next unless occ

          occ.state = "cancelled"
          occ.transfer_id = tr[:id]
          occ.transfer_reason = tr[:reason]
        end

        event_transfers.each do |tr|
          next unless tr[:transfer_type] == "moved"

          original_key = [tr[:schedule_event_id], tr[:original_date]]
          occurrences.delete(original_key)

          new_date = tr[:new_date]
          next unless new_date && new_date >= from_date && new_date <= to_date_val

          t = templates_by_id[tr[:schedule_event_id]]
          next unless t
          if holidays_by_date.key?(new_date) && !ignored_holiday_dates.include?(new_date) &&
             (makeup_source_dates.include?(new_date) || !weekday_transfer_applies?(t.group_id, weekday_transfers_by_date[new_date] || []))
            next
          end

          overrides = {
            date: new_date, state: (tr[:cancelled_at_destination] ? "cancelled" : "moved_in"), original_date: tr[:original_date],
            transfer_id: tr[:id], transfer_reason: tr[:reason]
          }

          if tr[:new_time_slot_id]
            ts = time_slots_by_id[tr[:new_time_slot_id]]
            if ts
              overrides[:time_slot_id] = ts[:id]
              overrides[:time_slot_start_time] = ts[:start_time]
              overrides[:time_slot_end_time] = ts[:end_time]
            end
          end

          if tr[:new_room_id]
            rm = rooms_by_id[tr[:new_room_id]]
            if rm
              overrides[:room_id] = rm[:id]
              overrides[:room_name] = rm[:name]
              overrides[:room_number] = rm[:number]
            end
          end

          unless tr[:new_room_ids].nil?
            room_rows = DatedAssignments.array(tr[:new_room_ids]).filter_map { |id| rooms_by_id[id.to_i] }
            primary = room_rows.first
            overrides[:room_id] = primary&.fetch(:id)
            overrides[:room_name] = primary&.fetch(:name)
            overrides[:room_number] = primary&.fetch(:number)
            overrides[:additional_rooms] = room_rows.drop(1).map { |room| room.transform_keys(&:to_s) }
          end
          unless tr[:new_teacher_on_kafedra_ids].nil?
            overrides[:teachers] = DatedAssignments.array(tr[:new_teacher_on_kafedra_ids]).filter_map { |id| teachers_by_membership[id.to_i] }
          end

          overrides[:subgroup_number] = tr[:new_subgroup_number] unless tr[:new_subgroup_number].nil?

          occurrences[[tr[:schedule_event_id], new_date]] = occurrence_from_template(t, **overrides)
        end

        if include_holiday_makeups
          holidays = db[:holidays].where(makeup_date: from_date..to_date_val).all
          holidays.select! { |holiday| dates_to_expand.include?(holiday[:makeup_date]) } if dates_to_expand
          holidays.each do |holiday|
            source_date = holiday[:holiday_date]
            source_window = expand(templates: holiday_source_templates(templates, source_date), anchor: source_date, weeks: 1,
                                   from: source_date, to: source_date, dates_to_expand: [source_date],
                                   student_group_ids: group_ids, ignored_holiday_dates: [source_date])
            source_window.occurrences.each do |source|
              next if source.state == "cancelled" || source.status.to_s == "cancelled"

              makeup = source.dup
              makeup.date = holiday[:makeup_date]
              makeup.state = "holiday_makeup"
              makeup.original_date = source_date
              makeup.holiday_id = holiday[:id]
              makeup.source_transfer_id = source.transfer_id
              makeup.transfer_id = nil
              occurrences[[makeup.id, makeup.date, :holiday_makeup, holiday[:id]]] = makeup
            end
          end
        end

        # STEP 4 — sort.
        sorted_occurrences = occurrences.values.sort_by { |o| [o.date, o.time_slot_start_time, o.subgroup_number] }

        # STEP 5 — the standalone "changes" list: every event_transfers row loaded in
        # STEP 1, regardless of whether its resulting occurrence landed in the window,
        # enriched from the matching template's own (un-overridden) descriptive fields.
        transfer_notices = event_transfers.map do |tr|
          t = templates_by_id[tr[:schedule_event_id]]
          TransferNotice.new(
            id: tr[:id], schedule_event_id: tr[:schedule_event_id], transfer_type: tr[:transfer_type],
            original_date: tr[:original_date], new_date: tr[:new_date],
            new_time_slot_id: tr[:new_time_slot_id], new_room_id: tr[:new_room_id], reason: tr[:reason],
            cancelled_at_destination: tr[:cancelled_at_destination],
            assignment_history: DatedAssignments.array(tr[:assignment_history]),
            subject_name: t&.subject_name, subject_short_name: t&.subject_short_name,
            activity_type_name: t&.activity_type_name, group_display_name: t&.group_display_name,
            room_name: t&.room_name, room_number: t&.room_number,
            time_slot_start_time: t&.time_slot_start_time, time_slot_end_time: t&.time_slot_end_time,
            teachers: t&.teachers
          )
        end.sort_by(&:original_date)

        OccurrenceWindow.new(
          anchor_date: anchor_date, start_date: from_date, end_date: to_date_val, weeks: weeks_arr,
          occurrences: sorted_occurrences, transfers: transfer_notices,
          holidays: holidays_by_date.map { |date, name| { date: date, name: name } }.sort_by { |h| h[:date] }
        )
      end

      # Effective weekday for `date` w.r.t. one template's own group. A group-scoped
      # weekday_transfers row (student_group_id == this template's group) wins over a
      # global row (student_group_id IS NULL); with neither, falls back to the plain
      # ISO weekday. Resolved per-template (not once per date) so a group-specific
      # override for one group never leaks onto another group's templates when a
      # single #expand call spans several groups (kafedra/teacher windows).
      # `student_group_ids` is the set of groups relevant to this whole query — every
      # template's own group_id is a member of it by construction.
      # { group_semester_id => { Date => period_kind } } for the window. One query
      # per group-semester, hoisted out of the per-date loop.
      # NOTE group_semester_id, not group_id: periods hang off student_group_semesters,
      # while `group_ids` elsewhere in this class holds student_groups.id (what
      # weekday_transfers references). Mixing them silently resolves no periods.
      def special_periods_by_group(templates, from_date, to_date_val)
        resolver = APIGeteway::Queries::SemesterResolver.new(@schedule_events)
        templates.map(&:group_semester_id).compact.uniq.each_with_object({}) do |gs_id, acc|
          acc[gs_id] = resolver.special_periods_for(
            group_semester_id: gs_id, from: from_date, to: to_date_val
          )
        end
      end

      def effective_weekday(date, group_id, student_group_ids, transfers_today)
        return APIGeteway::WeekParity.day_of_week(date) unless student_group_ids.include?(group_id)

        group_row = transfers_today.find { |wt| wt[:student_group_id] == group_id }
        return group_row[:follows_weekday] if group_row

        global_row = transfers_today.find { |wt| wt[:student_group_id].nil? }
        return global_row[:follows_weekday] if global_row

        APIGeteway::WeekParity.day_of_week(date)
      end

      def weekday_transfer_applies?(group_id, transfers_today)
        transfers_today.any? { |wt| wt[:student_group_id].nil? || wt[:student_group_id] == group_id }
      end

      def occurrence_from_template(t, **overrides)
        Occurrence.new(
          id: t.id, day_of_week: t.day_of_week, specific_date: t.specific_date,
          subgroup_number: t.subgroup_number, status: t.status, is_manual_change: t.is_manual_change,
          time_slot_id: t.time_slot_id, time_slot_start_time: t.time_slot_start_time,
          time_slot_end_time: t.time_slot_end_time,
          week_type_id: t.week_type_id, week_type_name: t.week_type_name,
          room_id: t.room_id, room_name: t.room_name, room_number: t.room_number,
          subject_id: t.subject_id, subject_name: t.subject_name, subject_short_name: t.subject_short_name,
          group_id: t.group_id, group_year_of_admission: t.group_year_of_admission,
          group_semester_id: t.group_semester_id, course: t.course,
          kafedra_id: t.kafedra_id, kafedra_name: t.kafedra_name,
          activity_type_id: t.activity_type_id, activity_type_name: t.activity_type_name,
          teachers: t.teachers,
          speciality_name: t.speciality_name,
          group_display_name: t.group_display_name,
          additional_rooms: t.additional_rooms,
          date: nil, state: "scheduled", original_date: nil, transfer_id: nil, transfer_reason: nil,
          **overrides
        )
      end

      def holidays_hash_in_range(from_date, to_date_val)
        db[:holidays].where(holiday_date: from_date..to_date_val).select_hash(:holiday_date, :name)
      end

      def holidays_in_range(from_date, to_date_val)
        holidays_hash_in_range(from_date, to_date_val)
          .map { |date, name| { date: date, name: name } }
          .sort_by { |h| h[:date] }
      end

      def to_date(value)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      end
    end
  end
end
