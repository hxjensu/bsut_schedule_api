# frozen_string_literal: true

require "date"
require "json"
require "set"
require "api_geteway/queries/dated_assignments"

module Admin
  module Scheduling
    class BuildGenerationSnapshot
      Unsupported = Class.new(StandardError) do
        attr_reader :code

        def initialize(code)
          @code = code
          super(code)
        end
      end

      include Deps[
        requirements: "repos.study_load_requirement_repo",
        assignments: "repos.teaching_assignment_repo",
        room_refs: "repos.assignment_room_reference_repo",
        rooms: "relations.rooms",
        event_repo: "repos.schedule_event_repo",
        hours: "scheduling.hours_calculator",
        subgroup_policy: "scheduling.subgroup_policy",
        settings: "settings",
        schedule_events: "relations.schedule_events",
        week_types: "relations.week_types",
        time_slots: "relations.time_slots",
        teacher_people: "relations.teachers",
        teacher_constraints: "repos.teacher_time_constraint_repo",
        room_reservations: "relations.room_reservations",
        event_transfers: "relations.event_transfers",
        weekday_transfers: "relations.weekday_transfers",
        semester_periods: "relations.student_group_semester_periods",
        teacher_schedule_wishes: "repos.teacher_schedule_wish_repo",
        preference_context: "scheduling.build_teacher_preference_context",
        faculties: "relations.faculties",
        semesters: "relations.semesters"
      ]

      DAY_CODES = { 1 => "monday", 2 => "tuesday", 3 => "wednesday", 4 => "thursday", 5 => "friday", 6 => "saturday", 7 => "sunday" }.freeze
      SOLVER_WEEK_TYPES = %w[both even odd].freeze

      def call(scope_type:, faculty_id:, semester_id:)
        event_repo.with_placement_lock do
          teacher_schedule_wishes.with_preference_context_lock do
            build_scope_snapshot(scope_type:, faculty_id:, semester_id:)
          end
        end
      end

      private

      def build_scope_snapshot(scope_type:, faculty_id:, semester_id:)
        semester = semesters.where(id: semester_id.to_i).one
        raise Unsupported, "SEMESTER_NOT_FOUND" unless semester
        faculty = faculty_id && faculties.where(id: faculty_id.to_i).one
        raise Unsupported, "FACULTY_NOT_FOUND" if scope_type.to_s == "faculty" && !faculty

        loaded = scope_type.to_s == "faculty" ?
          requirements.by_faculty(faculty_id: faculty_id, semester_id: semester_id) :
          requirements.by_semester(semester_id: semester_id)
        raise Unsupported, "NO_WORKLOAD_IN_SCOPE" if loaded.empty?

        build(loaded, semester:, faculty:, faculty_id:, scope_type:, semester_id:)
      end

      def build(loaded, semester:, faculty:, faculty_id:, scope_type:, semester_id:)
        requirement_ids = loaded.map { |row| value(row, :id).to_i }
        assignment_map = assignments.for_requirements(requirement_ids:)
        room_map = room_refs.for_requirements(requirement_ids:)
        breakdowns = event_repo.event_breakdown_for(requirement_ids:)
        split_groups = loaded.to_h do |row|
          activity = value(row, :activity_type)
          group_semester = value(value(row, :curriculum_stream), :student_group_semester)
          strategy = value(row, :split_strategy) || value(row, :split_stategy)
          groups = subgroup_policy.call(
            activity_short_name: value(activity, :short_name),
            students_now: value(group_semester, :students_now),
            lab_code: settings.lab_activity_code,
            threshold: settings.lab_split_threshold,
            split_strategy: strategy
          )
          [value(row, :id).to_i, groups]
        end
        split_ids = split_groups.filter_map { |id, groups| id if groups == [1, 2] }
        subgroup_breakdowns = if split_ids.empty?
          {}
        else
          {
            1 => event_repo.event_breakdown_for(requirement_ids: split_ids, subgroup_number: 1),
            2 => event_repo.event_breakdown_for(requirement_ids: split_ids, subgroup_number: 2)
          }
        end
        all_week_types = week_types.to_a.to_h { |row| [value(row, :id).to_i, value(row, :code).to_s] }
        all_slots = time_slots.order(:call_number).to_a
        slots_by_id = all_slots.to_h { |row| [value(row, :id).to_i, row] }
        slot_rows = all_slots.map do |row|
          { key: value(row, :id).to_s, number: value(row, :call_number).to_i,
            start: clock(value(row, :start_time)), end: clock(value(row, :end_time)) }
        end
        raise Unsupported, "NO_TIME_SLOTS" if slot_rows.empty?

        group_rows = {}
        requirement_rows = []
        source_rows = {}
        loaded.each do |row|
          stream = value(row, :curriculum_stream)
          group_semester = value(stream, :student_group_semester)
          group = value(group_semester, :student_group)
          raise Unsupported, "INCOMPLETE_WORKLOAD_LINK" unless stream && group_semester && group

          group_key = value(group_semester, :id).to_s
          group_label = group_label(group, group_semester)
          group_rows[group_key] ||= {
            key: group_key, label: group_label,
            students: value(group_semester, :students_now).to_i
          }
          id = value(row, :id).to_i
          source_rows[id] = row
          teachers = Array(assignment_map[id]).filter_map do |assignment|
            membership = value(assignment, :teacher_on_kafedra)
            person_id = value(membership, :teacher_id)
            person_id&.to_i&.to_s
          end.uniq
          raise Unsupported, "UNASSIGNED_TEACHER" if teachers.empty?
          teacher_on_kafedra_ids = Array(assignment_map[id]).filter_map do |assignment|
            membership = value(assignment, :teacher_on_kafedra)
            value(membership, :id)&.to_i&.to_s
          end.uniq

          hours_per_event = value(row, :hours_per_event).to_i
          raise Unsupported, "INVALID_LESSON_DURATION" unless hours_per_event.positive?
          raise Unsupported, "CONSECUTIVE_PAIR_REQUIREMENTS_UNSUPPORTED" if value(row, :requires_consecutive_pairs)
          subgroups = split_groups.fetch(id)
          raise Unsupported, "SUBGROUP_SCHEDULING_UNSUPPORTED" unless [0] == subgroups || [1, 2] == subgroups

          units = []
          subgroups.each do |subgroup_number|
            breakdown = subgroup_number.zero? ? (breakdowns[id] || {}) : (subgroup_breakdowns[subgroup_number][id] || {})
            remaining = hours.call(
              hours_per_event:, hours_assigned: value(row, :hours_assigned), breakdown:
            ).fetch(:control_sum)
            raise Unsupported, "NEGATIVE_WORKLOAD_BALANCE" if remaining.negative?

            lesson_units(remaining, hours_per_event).each do |unit|
              units << unit.merge(subgroup: subgroup_number, ordinal: units.length + 1)
            end
          end
          activity = value(row, :activity_type)

          refs = Array(room_map[id]).sort_by { |reference| value(reference, :priority_level).to_i }
          eligible_rooms = refs.filter_map do |reference|
            room = value(reference, :room)
            room && value(room, :id).to_s
          end.uniq
          subject = value(stream, :subject)
          requirement_rows << {
            key: id.to_s, group: group_key, subject: value(subject, :name).to_s,
            activity: value(activity, :short_name).to_s, teachers:, teacher_on_kafedra_ids:, eligible_rooms:,
            hours_per_event:, subgroups:,
            weekly_meetings: units.length, lesson_units: units,
            week_type: units.all? { |unit| unit[:week_types] == ["both"] } ? "both" : "even"
          }
        end
        solver_requirement_rows = solver_requirements(requirement_rows, source_rows, group_rows)
        semester_ranges = semester_date_ranges(group_rows.keys, semester_id:)

        profile_constraints = teacher_constraints.for_semester(semester_id).filter_map do |constraint|
          availability = value(constraint, :is_available)
          next unless [true, false].include?(availability)

          week_type = all_week_types[value(constraint, :week_type_id).to_i]
          next unless SOLVER_WEEK_TYPES.include?(week_type)
          slot = slots_by_id[value(constraint, :time_slot_id).to_i]
          day = DAY_CODES[value(constraint, :day_of_week).to_i]
          next unless slot && day

          { key: value(constraint, :id).to_s, teacher: value(constraint, :teacher_id).to_s,
            type: availability ? "available_slot" : "unavailable_slot", weekday: day,
            slots: [value(slot, :id).to_s], week_type: week_type,
            strength: availability ? "soft" : "hard" }
        end
        existing_events = build_existing_events(
          source_rows:, scope_type:, faculty_id:, semester_id:, all_week_types:, semester_ranges:
        )
        date_occurrences = build_date_occurrences(existing_events, semester_id:, all_week_types:)
        existing_room_ids = existing_events.flat_map { |event| Array(event[:rooms]) }.map(&:to_i).select(&:positive?).uniq
        existing_room_rows = existing_room_ids.empty? ? [] : rooms.where(id: existing_room_ids).to_a
        room_rows = room_map.values.flatten.filter_map { |reference| value(reference, :room) }
          .uniq { |room| value(room, :id) }
        room_rows += existing_room_rows.reject do |room|
          room_rows.any? { |assigned| value(assigned, :id).to_i == value(room, :id).to_i }
        end
        room_reservation_rows = build_room_reservations(room_map, slots_by_id, semester_ranges:, additional_room_ids: existing_room_ids)
        teacher_rows = teachers_for(requirement_rows, profile_constraints, existing_events)
        active_wishes = active_teacher_wishes(requirement_rows, semester_id)
        approved_preferences = approved_teacher_preferences(active_wishes, slot_rows, profile_constraints)

        {
          schema_version: 1,
          semester: { key: semester_id.to_s, label: "#{value(semester, :start_year)} · семестр #{value(semester, :number)}" },
          faculty: faculty ? { key: faculty_id.to_s, label: value(faculty, :name).to_s } : { key: "university", label: "Университет" },
          scope: { type: scope_type.to_s, faculty_id: faculty_id&.to_i },
          time_slots: slot_rows,
          week_types: all_week_types.map { |id, code| { key: id.to_s, code: } },
          groups: group_rows.values,
          teachers: teacher_rows,
          rooms: room_rows.map { |room| { key: value(room, :id).to_s, label: room_label(room), capacity: value(room, :capacity)&.to_i } },
          requirements: requirement_rows,
          solver_requirements: solver_requirement_rows,
          profile_constraints:,
          room_reservations: room_reservation_rows,
          teacher_wishes: active_wishes.map do |wish|
            { key: value(wish, :id).to_s, teacher: value(wish, :teacher_id).to_s,
              text: value(wish, :source_text).to_s, status: value(wish, :status).to_s }
          end,
          approved_preferences:,
          published_lessons: existing_events,
          date_occurrences:,
          sandbox_proposal: []
        }
      end

      def lesson_units(remaining, hours_per_event)
        return [] if remaining.zero?

        units = []
        residual = remaining
        while residual >= hours_per_event
          units << { ordinal: units.length + 1, week_types: ["both"] }
          residual -= hours_per_event
        end
        return units if residual.zero?

        alternating_credit = hours_per_event / 2
        raise Unsupported, "UNREPRESENTABLE_REMAINING_HOURS" unless alternating_credit.positive? && (residual % alternating_credit).zero?

        (residual / alternating_credit).times do
          units << { ordinal: units.length + 1, week_types: %w[even odd] }
        end
        units
      end

      def build_existing_events(source_rows:, scope_type:, faculty_id:, semester_id:, all_week_types:, semester_ranges:)
        grid = APIGeteway::Queries::ScheduleGrid.new(schedule_events)
        all_rows = grid.for_semester(semester_id:)
        special_periods = special_periods_for(
          all_rows.map { |row| value(row, :group_semester_id).to_i } + semester_ranges.keys
        )
        target_rows = if scope_type.to_s == "faculty"
          target = grid.for_faculty_in_semester(faculty_id:, semester_id:).map { |row| value(row, :id) }.to_set
          all_rows.select { |row| target.include?(value(row, :id)) }
        else
          all_rows
        end
        in_scope_event_ids = target_rows.map { |row| value(row, :id).to_i }.to_set
        raise Unsupported, "SPECIAL_PERIOD_ROWS_UNSUPPORTED" if target_rows.any? do |row|
          !SOLVER_WEEK_TYPES.include?(all_week_types[value(row, :week_type_id).to_i])
        end
        raise Unsupported, "SPLIT_SUBGROUP_ROWS_UNSUPPORTED" if target_rows.any? do |row|
          ![0, 1, 2].include?(value(row, :subgroup_number).to_i)
        end
        req_ids = target_rows.map { |row| value(row, :load_requirement_id).to_i }.uniq
        missing = req_ids - source_rows.keys
        raise Unsupported, "PUBLISHED_EVENT_WITHOUT_WORKLOAD" if missing.any?

        # Existing lessons outside a faculty are fixed resource blockers too:
        # teachers and rooms can be shared across faculties in the same semester.
        base_events = all_rows.map do |row|
          week_type = all_week_types[value(row, :week_type_id).to_i]
          week_type = "both" unless SOLVER_WEEK_TYPES.include?(week_type)
          requirement = source_rows[value(row, :load_requirement_id).to_i]
          stream = value(requirement, :curriculum_stream)
          group_semester = value(stream, :student_group_semester) if requirement
          group = value(group_semester, :student_group) if group_semester
          group_semester_id = value(group_semester, :id) || value(row, :group_semester_id)
          room_ids = [value(row, :room_id), *Array(value(row, :additional_rooms)).map { |room| value(room, :id) }]
            .compact.map(&:to_s).uniq
          subgroup = value(row, :subgroup_number).to_i
          subgroup = 0 unless [0, 1, 2].include?(subgroup)
          specific_date = value(row, :specific_date)
          weekday = specific_date ? specific_date.cwday : value(row, :day_of_week).to_i
          {
            key: value(row, :id).to_s,
            schedule_event_id: value(row, :id).to_i,
            event_batch_id: value(row, :event_batch_id)&.to_s,
            in_scope: in_scope_event_ids.include?(value(row, :id).to_i),
            group_semester_id: group_semester_id&.to_i,
            requirement: value(row, :load_requirement_id).to_s,
            group: (value(group_semester, :id) || group_semester_id).to_s,
            group_keys: [(value(group_semester, :id) || group_semester_id).to_s],
            student_group_id: value(group, :id) || value(row, :group_id),
            weekday: DAY_CODES.fetch(weekday),
            slot: value(row, :time_slot_id).to_s,
            room: room_ids.first,
            room_label: [value(row, :room_name), value(row, :room_number)].compact.map(&:to_s).reject(&:empty?).join(" "),
            rooms: room_ids,
            week_type: specific_date ? effective_week_type(specific_date, group_semester_id, special_periods) : week_type,
            date: specific_date&.iso8601,
            specific_date: specific_date&.iso8601,
            subgroup:,
            template_subgroup: subgroup,
            teachers: Array(value(row, :teachers)).filter_map do |teacher|
              # ScheduleGrid exposes the teacher profile ID as `id`; its
              # teacher_on_kafedra membership ID is a separate field.
              (teacher["id"] || teacher[:id])&.to_s
            end.uniq,
            dated: !specific_date.nil?
          }
        end
        base_events + transferred_event_blockers(base_events, semester_ranges:, special_periods:) +
          weekday_transfer_blockers(base_events, semester_ranges:, special_periods:)
      end

      def transferred_event_blockers(published, semester_ranges:, special_periods:)
        event_ids = published.map { |event| event[:key].to_i }
        by_id = published.to_h { |event| [event[:key].to_i, event] }
        event_transfers.where(schedule_event_id: event_ids).to_a.filter_map do |transfer|
          next unless value(transfer, :transfer_type).to_s == "moved"
          next if value(transfer, :cancelled_at_destination)
          date = value(transfer, :new_date)
          next unless date && date >= Date.today
          source = by_id[value(transfer, :schedule_event_id).to_i]
          next unless source && in_semester_range?(date, source[:group], semester_ranges)

          room_override = value(transfer, :new_room_ids)
          rooms = if room_override.nil?
                    [(value(transfer, :new_room_id) || source[:room])&.to_s, *Array(source[:rooms]).drop(1)].compact.uniq
                  else
                    APIGeteway::Queries::DatedAssignments.array(room_override).map(&:to_s)
                  end
          teacher_override = value(transfer, :new_teacher_on_kafedra_ids)
          teachers = if teacher_override.nil?
                       source[:teachers]
                     else
                       APIGeteway::Queries::DatedAssignments.new(schedule_events)
                         .teachers(ids: APIGeteway::Queries::DatedAssignments.array(teacher_override)).map { |teacher| teacher["id"].to_s }
                     end

          source.merge(
            key: "transfer-#{value(transfer, :id)}", weekday: DAY_CODES.fetch(date.cwday),
            transfer_id: value(transfer, :id).to_i, original_date: value(transfer, :original_date)&.iso8601,
            slot: (value(transfer, :new_time_slot_id) || source[:slot]).to_s,
            room: rooms.first, rooms: rooms, teachers: teachers,
            subgroup: value(transfer, :new_subgroup_number).nil? ? source[:subgroup] : value(transfer, :new_subgroup_number).to_i,
            week_type: effective_week_type(date, source[:group_semester_id], special_periods),
            date: date.iso8601, dated: true
          )
        end
      end

      # Resolve only dates affected by calendar overlays, using the same occurrence
      # engine as the published timetable. Recurring templates remain in
      # published_lessons for broad weekly checks; these rows add exact-date truth.
      def build_date_occurrences(published, semester_id:, all_week_types:)
        db = schedule_events.dataset.naked.db
        grid = APIGeteway::Queries::ScheduleGrid.new(schedule_events)
        rows = grid.for_semester(semester_id:)
        ranges = semester_periods
          .join(:student_group_semesters, id: :student_group_semester_id)
          .where(Sequel[:student_group_semesters][:semester_id] => semester_id.to_i,
                 Sequel[:student_group_semester_periods][:period_kind] => "semester")
          .to_a.filter_map do |period|
            start_date = value(period, :start_date)
            end_date = value(period, :end_date)
            next unless start_date && end_date && start_date <= end_date

            [value(period, :student_group_semester_id).to_i, [start_date, end_date]]
          end.to_h
        event_ids = rows.map { |row| value(row, :id).to_i }
        group_ids = rows.map { |row| value(row, :group_id).to_i }.uniq
        group_semester_ids = rows.map { |row| value(row, :group_semester_id).to_i }.uniq
        dates = rows.filter_map { |row| value(row, :specific_date) }
        db[:event_transfers].where(schedule_event_id: event_ids).all.each do |transfer|
          dates << transfer[:original_date] << transfer[:new_date]
        end
        db[:weekday_transfers]
          .where(Sequel.|({ student_group_id: group_ids }, { student_group_id: nil }))
          .select_map(:transfer_date).each { |date| dates << date }
        used_rooms = rows.flat_map do |row|
          [value(row, :room_id), *Array(value(row, :additional_rooms)).map { |room| value(room, :id) }]
        end.compact.uniq
        if used_rooms.any?
          db[:room_reservations].where(status: "active", room_id: used_rooms)
            .select_map(:reserved_date).each { |date| dates << date }
        end
        range_bounds = ranges.values
        makeup_dates = []
        if range_bounds.any?
          bounds = range_bounds.map(&:first).min..range_bounds.map(&:last).max
          db[:holidays].where(Sequel.|({ holiday_date: bounds }, { makeup_date: bounds }))
            .select_map([:holiday_date, :makeup_date]).each do |source, makeup|
              dates << source << makeup
              makeup_dates << makeup if makeup
            end
        end
        db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_ids)
          .where(period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS).all.each do |period|
            (period[:start_date]..period[:end_date]).each { |date| dates << date }
          end
        dates = dates.compact.uniq.select do |date|
          date >= Date.today && (makeup_dates.include?(date) || ranges.any? { |_id, (start_date, end_date)| date >= start_date && date <= end_date })
        end.sort
        return [] if dates.empty?

        source_by_id = published.select { |row| row[:schedule_event_id] }
          .group_by { |row| row[:schedule_event_id].to_i }
        APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
          .for_group_semesters_on_dates(group_semester_ids:, dates:).filter_map do |occurrence|
            range = ranges[occurrence.group_semester_id]
            source_in_range = occurrence.state == "holiday_makeup" && range && occurrence.original_date.between?(*range)
            next unless range && (occurrence.date.between?(*range) || source_in_range) && occurrence.state != "cancelled"

            source = source_by_id[occurrence.id]&.find { |row| !row[:dated] } || source_by_id[occurrence.id]&.first
            next unless source

            room_ids = [occurrence.room_id, *Array(occurrence.additional_rooms).map { |room| value(room, :id) }]
              .compact.map(&:to_s).uniq
            code = all_week_types[occurrence.week_type_id.to_i]
            { **source, key: "occ-#{occurrence.id}-#{occurrence.date.iso8601}", origin: "published_occurrence",
              weekday: DAY_CODES.fetch(occurrence.date.cwday), slot: occurrence.time_slot_id.to_s,
              room: room_ids.first, rooms: room_ids, week_type: SOLVER_WEEK_TYPES.include?(code) ? code : "both",
              date: occurrence.date.iso8601, dated: true, subgroup: occurrence.subgroup_number.to_i,
              teachers: Array(occurrence.teachers).filter_map { |teacher| (teacher["id"] || teacher[:id])&.to_s }.uniq,
              occurrence_state: occurrence.state.to_s, original_date: occurrence.original_date&.iso8601,
              transfer_id: occurrence.transfer_id }
          end
      end

      def weekday_transfer_blockers(published, semester_ranges:, special_periods:)
        selected_group_ids = published.map { |event| event[:student_group_id] }.uniq
        weekday_transfers.where { transfer_date >= Date.today }.to_a.flat_map do |transfer|
          group_id = value(transfer, :student_group_id)
          next [] if group_id && !selected_group_ids.include?(group_id.to_i)

          date = value(transfer, :transfer_date)
          follows_weekday = value(transfer, :follows_weekday).to_i
          next [] unless date && date.cwday.between?(1, 6)

          published.filter_map do |event|
            next unless in_semester_range?(date, event[:group], semester_ranges)
            next if event[:dated]
            next if group_id && event[:student_group_id] != group_id.to_i
            next unless event[:weekday] == DAY_CODES[follows_weekday]

            event.merge(key: "weekday-transfer-#{value(transfer, :id)}-#{event[:key]}",
                        weekday: DAY_CODES.fetch(date.cwday),
                        week_type: effective_week_type(date, event[:group_semester_id], special_periods),
                        date: date.iso8601, dated: true)
          end
        end
      end

      def special_periods_for(group_semester_ids)
        semester_periods
          .where(student_group_semester_id: group_semester_ids.uniq,
                 period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
          .to_a.group_by { |period| value(period, :student_group_semester_id).to_i }
      end

      def effective_week_type(date, group_semester_id, special_periods)
        period_kind = Array(special_periods[group_semester_id.to_i]).find do |period|
          period_start = value(period, :start_date)
          period_end = value(period, :end_date)
          period_start && period_end && date.between?(period_start, period_end)
        end&.then { |period| value(period, :period_kind).to_s }
        APIGeteway::WeekParity.codes_for_period(date, period_kind).first.to_s
      end

      def build_room_reservations(room_map, slots_by_id, semester_ranges:, additional_room_ids: [])
        room_ids = room_map.values.flatten.filter_map do |reference|
          room = value(reference, :room)
          value(room, :id).to_i if room
        end.uniq
        room_ids |= Array(additional_room_ids).map(&:to_i).select(&:positive?)
        return [] if room_ids.empty?
        ranges = semester_ranges.values.compact
        return [] if ranges.empty?
        first_date = ranges.map(&:first).min
        last_date = ranges.map(&:last).max

        special_periods = special_periods_for(semester_ranges.keys)

        room_reservations.where(room_id: room_ids, status: "active")
          .where { reserved_date >= Date.today && reserved_date >= first_date && reserved_date <= last_date }
          .to_a.filter_map do |reservation|
            date = value(reservation, :reserved_date)
            slot = slots_by_id[value(reservation, :time_slot_id).to_i]
            next unless in_any_semester_range?(date, ranges) && date.cwday.between?(1, 6) && slot

            active_week_types = semester_ranges.filter_map do |group_semester_id, (start_date, end_date)|
              next unless date.between?(start_date, end_date)

              period_kind = Array(special_periods[group_semester_id.to_i]).find do |period|
                period_start = value(period, :start_date)
                period_end = value(period, :end_date)
                period_start && period_end && date.between?(period_start, period_end)
              end&.then { |period| value(period, :period_kind).to_s }
              APIGeteway::WeekParity.codes_for_period(date, period_kind)
            end.flatten.uniq

            active_week_types.map do |week_type|
              { key: value(reservation, :id).to_s, room: value(reservation, :room_id).to_s,
                weekday: DAY_CODES.fetch(date.cwday), slot: value(slot, :id).to_s,
                week_type: week_type.to_s, date: date.iso8601 }
            end
          end
      end

      def semester_date_ranges(group_semester_ids, semester_id:)
        ranges = semester_periods
          .join(:student_group_semesters, id: :student_group_semester_id)
          .where(Sequel[:student_group_semesters][:semester_id] => semester_id.to_i,
                 Sequel[:student_group_semester_periods][:period_kind] => "semester")
          .to_a.filter_map do |period|
          start_date = value(period, :start_date)
          end_date = value(period, :end_date)
          next unless start_date && end_date && start_date <= end_date

          [value(period, :student_group_semester_id).to_i, [start_date, end_date]]
        end
        ranges = ranges.to_h
        expected_group_ids = group_semester_ids.map(&:to_i).to_set
        raise Unsupported, "SEMESTER_DATES_UNCONFIGURED" unless expected_group_ids.subset?(ranges.keys.to_set)

        ranges
      end

      def in_semester_range?(date, group_semester_id, ranges)
        range = ranges[group_semester_id.to_i]
        date && (!range || (date >= range[0] && date <= range[1]))
      end

      def in_any_semester_range?(date, ranges)
        ranges.any? { |start_date, end_date| in_range?(date, start_date, end_date) }
      end

      def in_range?(date, start_date, end_date)
        date && date >= start_date && date <= end_date
      end

      def teachers_for(requirements, constraints, events)
        keys = requirements.flat_map { |row| row[:teachers] } + constraints.map { |row| row[:teacher] } +
          events.flat_map { |event| event[:teachers] }
        people = teacher_people.where(id: keys.uniq.map(&:to_i)).to_a.to_h do |person|
          [value(person, :id).to_s,
           [value(person, :last_name), value(person, :first_name), value(person, :middle_name)]
             .compact.map(&:to_s).reject(&:empty?).join(" ")]
        end
        keys.uniq.map { |key| { key:, label: people.fetch(key, "Имя не указано") } }
      end

      def active_teacher_wishes(requirements, semester_id)
        teacher_ids = requirements.flat_map { |row| row[:teachers] }.uniq.map(&:to_i)
        return [] if teacher_ids.empty?

        teacher_schedule_wishes.for_semester(semester_id:).select do |wish|
          teacher_ids.include?(value(wish, :teacher_id).to_i) && %w[submitted review approved].include?(value(wish, :status).to_s)
        end.map do |wish|
          next wish unless value(wish, :status).to_s == "approved"

          current_fingerprint = preference_context.fingerprint(preference_context.call(
            teacher_id: value(wish, :teacher_id), semester_id:
          ), requirement_id: value(wish, :load_requirement_id))
          stored_fingerprint = value(wish, :context_fingerprint).to_s
          stored_compiler_version = value(wish, :compiler_version).to_s
          current_compiler_version = CompileTeacherWish::VERSION
          context_is_current = !stored_fingerprint.empty? && stored_fingerprint == current_fingerprint
          compiler_is_current = stored_compiler_version == current_compiler_version
          next wish if context_is_current && compiler_is_current

          findings = json_array(value(wish, :findings)) + [{
            "code" => "STALE_APPROVED_CONTEXT", "severity" => "review",
            "sources" => [value(wish, :id).to_s],
            "message" => "Профиль, нагрузка или версия разбора текста изменились после одобрения. Пожелание нужно проверить заново; до повторного одобрения оно не учитывается при составлении."
          }]
          teacher_schedule_wishes.invalidate_approved_context(
            id: value(wish, :id), expected_fingerprint: value(wish, :context_fingerprint),
            expected_compiler_version: value(wish, :compiler_version), findings:
          ) || wish
        end
      end

      def approved_teacher_preferences(wishes, slot_rows, profile_constraints)
        slot_ids = slot_rows.to_h { |row| ["p#{row[:number]}", row[:key]] }
        wishes.select { |wish| value(wish, :status).to_s == "approved" }.flat_map do |wish|
          json_array(value(wish, :compiled_proposals)).filter_map do |proposal|
            proposal = stringify_json_keys(proposal)
            next unless %w[consecutive_lessons unavailable_slot available_slot].include?(proposal["type"])

            if proposal["slots"].is_a?(Array)
              proposal["slots"] = proposal["slots"].filter_map { |slot| slot_ids[slot.to_s] }
              next if proposal["slots"].empty?
            end
            next if profile_contradiction?(proposal, value(wish, :teacher_id).to_s, profile_constraints)

            proposal.reject { |key, _value| key == "display_label" }.merge("status" => "approved")
          end
        end
      end

      def profile_contradiction?(proposal, teacher_id, profile_constraints)
        # A hard profile unavailability blocks an affirmative text wish. A
        # profile's available slot does not cancel a teacher's soft wish to
        # avoid that time; only profile unavailability is an assignment ban.
        opposite = "unavailable_slot" if proposal["type"] == "available_slot"
        return false unless opposite && proposal["weekday"] && proposal["slots"].is_a?(Array)

        profile_constraints.any? do |constraint|
          constraint[:teacher] == teacher_id && constraint[:type] == opposite &&
            constraint[:weekday] == proposal["weekday"] &&
            (constraint[:slots] & proposal["slots"]).any? &&
            weeks_overlap?(constraint[:week_type], proposal["week_type"] || "both")
        end
      end

      def weeks_overlap?(left, right)
        left == right || left == "both" || right == "both"
      end

      def json_array(value)
        parsed = value.is_a?(String) ? JSON.parse(value) : value
        parsed.is_a?(Array) ? parsed : []
      rescue JSON::ParserError
        []
      end

      def stringify_json_keys(value)
        case value
        when Hash
          value.each_with_object({}) do |(key, child), result|
            result[key.to_s] = stringify_json_keys(child)
          end
        when Array
          value.map { |child| stringify_json_keys(child) }
        else
          value
        end
      end

      def solver_requirements(requirements, source_rows, group_rows)
        by_key = requirements.to_h { |row| [row[:key].to_i, row] }
        tuples = source_rows.group_by do |_id, row|
          stream = value(row, :curriculum_stream)
          [value(stream, :kafedra_id), value(stream, :subject_id), value(row, :activity_type_id), value(row, :hours_per_event)]
        end
        consumed = Set.new

        tuples.values.filter_map do |entries|
          ids = entries.map(&:first).uniq
          rows = ids.filter_map { |id| by_key[id] }
          group_semester_ids = entries.map do |_id, row|
            value(value(row, :curriculum_stream), :group_semester_id).to_i
          end.uniq
          next if rows.empty?
          next if group_semester_ids.length == 1
          raise Unsupported, "AMBIGUOUS_STREAM_REQUIREMENTS" unless rows.length == group_semester_ids.length

          teacher_sets = rows.map { |row| Array(row[:teachers]).map(&:to_s).sort }.uniq
          assignment_sets = rows.map { |row| Array(row[:teacher_on_kafedra_ids]).map(&:to_s).sort }.uniq
          raise Unsupported, "INCOMPATIBLE_STREAM_TEACHERS" unless teacher_sets.one? && assignment_sets.one?

          unit_signatures = rows.map do |row|
            Array(row[:lesson_units]).map do |unit|
              [Array(unit[:week_types]).map(&:to_s), unit[:subgroup].to_i]
            end
          end.uniq
          raise Unsupported, "INCOMPATIBLE_STREAM_LESSON_UNITS" unless unit_signatures.one?

          room_lists = rows.map { |row| Array(row[:eligible_rooms]).map(&:to_s) }
          shared_rooms = room_lists.first.select { |room_id| room_lists.drop(1).all? { |list| list.include?(room_id) } }
          if room_lists.all?(&:any?) && shared_rooms.empty?
            raise Unsupported, "NO_SHARED_STREAM_ROOM"
          end
          keys = rows.map { |row| row[:key].to_s }
          groups = rows.map { |row| row[:group].to_s }.uniq
          labels = groups.map { |group_key| group_rows.fetch(group_key).fetch(:label) }
          sizes = groups.map { |group_key| group_rows.fetch(group_key).fetch(:students).to_i }
          merged = rows.first.merge(
            requirement_keys: keys,
            group_keys: groups,
            group_labels: labels,
            group_sizes: sizes,
            group_label: labels.join(" / "),
            eligible_rooms: shared_rooms,
            lesson_units: Array(rows.first[:lesson_units]).map { |unit| unit.merge(requirement_keys: keys) }
          )
          consumed.merge(ids)
          merged
        end.then do |merged_rows|
          singles = requirements.reject { |row| consumed.include?(row[:key].to_i) }.map do |row|
            group_key = row[:group].to_s
            row.merge(
              requirement_keys: [row[:key].to_s], group_keys: [group_key],
              group_labels: [group_rows.fetch(group_key).fetch(:label)],
              group_sizes: [group_rows.fetch(group_key).fetch(:students).to_i],
              group_label: group_rows.fetch(group_key).fetch(:label)
            )
          end
          (singles + merged_rows).sort_by { |row| row[:key].to_i }
        end
      end

      def room_label(room)
        [value(room, :name), value(room, :number)].compact.map(&:to_s).reject(&:empty?).join(" ")
      end

      def group_label(group, group_semester)
        speciality = value(group, :speciality)
        speciality_name = value(speciality, :name).to_s
        semester = value(group_semester, :semester)
        admission = value(group, :year_of_admission)
        return speciality_name.empty? ? "Учебная группа" : speciality_name unless admission

        start_year = value(semester, :start_year).to_i
        admission_year = admission.respond_to?(:year) ? admission.year : Date.parse(admission.to_s).year
        course = start_year - admission_year + 1
        return "#{speciality_name} #{course} курс" if !speciality_name.empty? && course.positive?

        speciality_name.empty? ? "Учебная группа" : speciality_name
      rescue Date::Error
        speciality_name.empty? ? "Учебная группа" : speciality_name
      end

      def clock(value)
        value.respond_to?(:strftime) ? value.strftime("%H:%M") : value.to_s
      end

      def value(row, key)
        return nil if row.nil?

        return row.public_send(key) if row.respond_to?(key)
        return row[key] || row[key.to_s] if row.is_a?(Hash)

        nil
      end
    end
  end
end
