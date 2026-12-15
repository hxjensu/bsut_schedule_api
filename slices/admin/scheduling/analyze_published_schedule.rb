# frozen_string_literal: true

require "json"
require "set"

module Admin
  module Scheduling
    # Read-only checks for recurring templates and dates affected by exceptions.
    class AnalyzePublishedSchedule
      include Deps[
        events: "relations.schedule_events",
        week_types: "relations.week_types",
        constraints: "repos.teacher_time_constraint_repo",
        wishes: "repos.teacher_schedule_wish_repo"
      ]

      WEEKDAYS = { 1 => "monday", 2 => "tuesday", 3 => "wednesday",
                   4 => "thursday", 5 => "friday", 6 => "saturday" }.freeze
      SOFT_PREFERENCE_TYPES = %w[available_slot unavailable_slot consecutive_lessons].freeze

      def call(semester_id:, faculty_id: nil)
        db = events.dataset.naked.db
        grid = APIGeteway::Queries::ScheduleGrid.new(events)
        all_rows = grid.for_semester(semester_id:)
        target_ids = if faculty_id
          grid.for_faculty_in_semester(faculty_id:, semester_id:).map(&:id).to_set
        else
          all_rows.map(&:id).to_set
        end
        codes = week_types.to_a.to_h { |row| [value(row, :id), value(row, :code).to_s] }
        batches = events.dataset.naked.where(id: all_rows.map(&:id))
          .select(:id, :event_batch_id).to_h { |row| [row[:id], row[:event_batch_id]] }
        dated, recurring = all_rows.partition { |row| row.specific_date }
        findings = []
        by_cell = recurring.group_by { |row| [row.day_of_week, row.time_slot_id] }

        by_cell.each_value do |rows|
          rows.each_with_index do |left, index|
            rows.drop(index + 1).each do |right|
              next unless target_ids.include?(left.id) || target_ids.include?(right.id)
              next unless overlap?(codes[left.week_type_id], codes[right.week_type_id])

              ids = [left.id, right.id].sort
              same_batch = batches[left.id] && batches[left.id] == batches[right.id]
              common_teachers = teacher_ids(left) & teacher_ids(right)
              common_rooms = room_ids(left) & room_ids(right)
              findings << finding("TEACHER_CLASH", ids) if common_teachers.any? && !same_batch
              findings << finding("ROOM_CLASH", ids) if common_rooms.any? && !same_batch
              if left.group_semester_id == right.group_semester_id && subgroup_overlap?(left, right)
                findings << finding("GROUP_CLASH", ids)
              end
            end
          end
        end

        semester_constraints = constraints.for_semester(semester_id)
        blocked = semester_constraints.select { |row| value(row, :is_available) == false }
        blocked_by_teacher = blocked.group_by { |row| value(row, :teacher_id) }
        slot_numbers = db[:time_slots].select(:id, :call_number).all.to_h do |slot|
          [slot[:id].to_i, slot[:call_number].to_i]
        end
        approved_wishes = wishes.for_semester(semester_id:).select do |wish|
          value(wish, :status).to_s == "approved"
        end
        findings.concat(soft_preference_findings(
          wishes: approved_wishes, recurring:, target_ids:, week_codes: codes, slot_numbers:,
          profile_constraints: semester_constraints
        ))
        recurring.each do |row|
          next unless target_ids.include?(row.id)

          teacher_ids(row).each do |teacher_id|
            matching = Array(blocked_by_teacher[teacher_id]).any? do |constraint|
              value(constraint, :day_of_week) == row.day_of_week && value(constraint, :time_slot_id) == row.time_slot_id &&
                overlap?(codes[value(constraint, :week_type_id)], codes[row.week_type_id])
            end
            findings << finding("TEACHER_UNAVAILABLE", [row.id]) if matching
          end
        end

        semester_ranges = db[:student_group_semester_periods]
          .join(Sequel[:student_group_semesters].as(:sgs),
                Sequel[:sgs][:id] => Sequel[:student_group_semester_periods][:student_group_semester_id])
          .where(Sequel[:sgs][:semester_id] => semester_id.to_i)
          .where(Sequel[:student_group_semester_periods][:period_kind] => "semester")
          .select(Sequel[:student_group_semester_periods][:student_group_semester_id],
                  Sequel[:student_group_semester_periods][:start_date],
                  Sequel[:student_group_semester_periods][:end_date])
          .all.to_h do |period|
            [period[:student_group_semester_id], [period[:start_date], period[:end_date]]]
          end
        group_semester_ids = all_rows.map(&:group_semester_id).compact.uniq
        group_ids = all_rows.map(&:group_id).compact.uniq
        skipped_dated_events = dated.count do |row|
          target_ids.include?(row.id) &&
            (!semester_ranges.key?(row.group_semester_id) || row.specific_date < semester_ranges[row.group_semester_id][0] ||
              row.specific_date > semester_ranges[row.group_semester_id][1])
        end
        dates = exception_dates(db, all_rows, group_semester_ids, group_ids, semester_ranges)
        occurrence_window = APIGeteway::Queries::ScheduleOccurrences.new(events)
          .for_group_semesters_on_dates(group_semester_ids:, dates:)
        date_occurrences = occurrence_window.select do |occurrence|
          range = semester_ranges[occurrence.group_semester_id]
          source_in_range = occurrence.state == "holiday_makeup" && range && occurrence.original_date.between?(*range)
          range && (occurrence.date.between?(*range) || source_in_range) && occurrence.state != "cancelled"
        end
        date_occurrences.group_by { |occurrence| [occurrence.date, occurrence.time_slot_id] }.each do |(date, _slot), rows|
          rows.each_with_index do |left, index|
            rows.drop(index + 1).each do |right|
              next unless target_ids.include?(left.id) || target_ids.include?(right.id)

              ids = [left.id, right.id].sort
              same_batch = batches[left.id] && batches[left.id] == batches[right.id]
              findings << finding("TEACHER_CLASH", ids, date:) if (teacher_ids(left) & teacher_ids(right)).any? && !same_batch
              findings << finding("ROOM_CLASH", ids, date:) if (room_ids(left) & room_ids(right)).any? && !same_batch
              if left.group_semester_id == right.group_semester_id && subgroup_overlap?(left, right)
                findings << finding("GROUP_CLASH", ids, date:)
              end
            end
          end
        end

        special_periods = db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_ids)
          .where(period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
          .all
        date_occurrences.each do |occurrence|
          next unless target_ids.include?(occurrence.id)

          special_kind = special_periods.find do |period|
            period[:student_group_semester_id] == occurrence.group_semester_id &&
              occurrence.date >= period[:start_date] && occurrence.date <= period[:end_date]
          end&.fetch(:period_kind) || "semester"
          active_codes = APIGeteway::WeekParity.codes_for_period(occurrence.date, special_kind)
          unavailable = Array(blocked_by_teacher.values).flatten.any? do |constraint|
            teacher_ids(occurrence).include?(value(constraint, :teacher_id)) &&
              value(constraint, :day_of_week) == APIGeteway::WeekParity.day_of_week(occurrence.date) &&
              value(constraint, :time_slot_id) == occurrence.time_slot_id &&
              active_codes.include?(codes[value(constraint, :week_type_id)])
          end
          findings << finding("TEACHER_UNAVAILABLE", [occurrence.id], date: occurrence.date) if unavailable
        end

        reservations = db[:room_reservations]
          .where(status: "active", reserved_date: dates, time_slot_id: date_occurrences.map(&:time_slot_id).uniq)
          .all.to_h { |row| [[row[:room_id], row[:reserved_date], row[:time_slot_id]], true] }
        date_occurrences.each do |occurrence|
          next unless target_ids.include?(occurrence.id)

          room_ids(occurrence).each do |room_id|
            key = [room_id, occurrence.date, occurrence.time_slot_id]
          findings << finding("ROOM_RESERVED", [occurrence.id], date: occurrence.date) if reservations.key?(key)
        end

        findings.concat(room_capacity_findings(db, all_rows, target_ids, batches))
        end

        rows_by_id = all_rows.to_h { |row| [row.id, row] }
        dated_by_id = date_occurrences.group_by(&:id)
        enriched = findings.uniq.map do |item|
          dated_lessons = item[:event_ids].flat_map do |id|
            Array(dated_by_id[id]).select { |occurrence| !item[:date] || occurrence.date == item[:date] }
              .map do |occurrence|
                { id:, group_semester_id: occurrence.group_semester_id,
                  group: occurrence.group_display_name.to_s, subject: occurrence.subject_name.to_s,
                  day_of_week: APIGeteway::WeekParity.day_of_week(occurrence.date), date: occurrence.date.iso8601,
                  time: occurrence.time_slot_start_time.to_s, state: occurrence.state.to_s,
                  original_date: occurrence.original_date&.iso8601 }
              end
          end
          recurring_lessons = item[:event_ids].filter_map do |id|
            row = rows_by_id[id]
            next unless row
            { id:, group_semester_id: row.group_semester_id, group: row.group_display_name.to_s,
              subject: row.subject_name.to_s, day_of_week: row.day_of_week,
              time: row.time_slot_start_time.to_s }
          end
          lessons = item[:date] ? dated_lessons : (dated_lessons + recurring_lessons).uniq
          item.merge(lessons:, date: item[:date]&.iso8601)
        end
        {
          findings: enriched,
          coverage: {
            checked_recurring_events: recurring.count { |row| target_ids.include?(row.id) },
            checked_exception_dates: dates.length,
            checked_dated_events: date_occurrences.map(&:id).uniq.count { |id| target_ids.include?(id) },
            skipped_dated_events:,
            dated_exceptions_checked: true,
            room_reservations_checked: true,
            room_capacity_checked: true
          }
        }
      end

      private

      def value(row, key)
        row.respond_to?(key) ? row.public_send(key) : row[key]
      end

      def soft_preference_findings(wishes:, recurring:, target_ids:, week_codes:, slot_numbers:, profile_constraints:)
        target_teachers = recurring.select { |row| target_ids.include?(row.id) }.flat_map { |row| teacher_ids(row) }.to_set
        findings = []

        wishes.each do |wish|
          teacher_id = value(wish, :teacher_id).to_i
          next unless target_teachers.include?(teacher_id)

          json_array(value(wish, :compiled_proposals)).each do |proposal|
            proposal = proposal.to_h { |key, item| [key.to_s, item] }
            type = proposal["type"].to_s
            next unless SOFT_PREFERENCE_TYPES.include?(type)

            scope = proposal["scope"].is_a?(Hash) ? proposal["scope"] : {}
            next if scope["teacher"] && scope["teacher"].to_i != teacher_id

            requirement_id = scope["requirement"]&.to_i
            slots = Array(proposal["slots"]).filter_map do |slot|
              match = slot.to_s.match(/\Ap(\d+)\z/)
              next unless match

              slot_numbers.key(match[1].to_i)
            end
            next if %w[available_slot unavailable_slot].include?(type) && slots.empty?

            rule_week = proposal["week_type"].to_s
            rule_week = "both" unless %w[both even odd].include?(rule_week)
            weekday = proposal["weekday"].to_s
            if slot_preference_contradicts_profile?(type, teacher_id, weekday, slots, rule_week,
                                                     profile_constraints, slot_numbers, week_codes)
              next
            end

            matching = recurring.select do |row|
              teacher_ids(row).include?(teacher_id) &&
                (requirement_id.nil? || value(row, :load_requirement_id).to_i == requirement_id)
            end
            matched_slots = matching.select do |row|
              WEEKDAYS[value(row, :day_of_week).to_i] == weekday && slots.include?(value(row, :time_slot_id).to_i) &&
                overlap?(rule_week, week_codes[value(row, :week_type_id)])
            end

            violated = case type
                       when "available_slot" then matched_slots.empty?
                       when "unavailable_slot" then matched_slots.any?
                       when "consecutive_lessons"
                         !consecutive_preference_met?(matching, rule_week, week_codes, slot_numbers,
                                                      proposal["pair_count"])
                       end
            next unless violated

            affected = type == "unavailable_slot" ? matched_slots : matching
            findings << {
              code: "TEACHER_SOFT_PREFERENCE_NOT_MET", severity: "review",
              event_ids: affected.map { |row| row.id.to_i }.uniq.sort,
              date: nil, sources: [value(wish, :id).to_s],
              message: soft_preference_message(type)
            }
          end
        end
        findings
      end

      def json_array(value)
        value = JSON.parse(value) if value.is_a?(String)
        value.is_a?(Array) ? value.select { |item| item.is_a?(Hash) } : []
      rescue JSON::ParserError
        []
      end

      def slot_preference_contradicts_profile?(type, teacher_id, weekday, slots, rule_week,
                                               profile_constraints, slot_numbers, week_codes)
        opposite_availability = { "available_slot" => false, "unavailable_slot" => true }[type]
        return false unless opposite_availability

        profile_constraints.any? do |constraint|
          next false unless value(constraint, :teacher_id).to_i == teacher_id &&
                            value(constraint, :is_available) == opposite_availability &&
                            WEEKDAYS[value(constraint, :day_of_week).to_i] == weekday &&
                            slots.include?(value(constraint, :time_slot_id).to_i)

          overlap?(rule_week, week_codes[value(constraint, :week_type_id)])
        end
      end

      def consecutive_preference_met?(rows, rule_week, week_codes, slot_numbers, requested_pairs)
        pair_count = [requested_pairs.to_i, 1].max
        %w[even odd].any? do |week|
          next false unless overlap?(rule_week, week)

          pairs = Set.new
          rows.combination(2) do |left, right|
            left_code = week_codes[value(left, :week_type_id)]
            right_code = week_codes[value(right, :week_type_id)]
            next unless overlap?(week, left_code) && overlap?(week, right_code)
            next unless value(left, :day_of_week).to_i == value(right, :day_of_week).to_i

            left_slot = slot_numbers[value(left, :time_slot_id).to_i]
            right_slot = slot_numbers[value(right, :time_slot_id).to_i]
            next unless left_slot && right_slot && (left_slot - right_slot).abs == 1

            pairs << [left.id.to_i, right.id.to_i].sort
          end
          pairs.length >= pair_count
        end
      end

      def soft_preference_message(type)
        detail = if type == "consecutive_lessons"
          "нет указанного количества занятий подряд"
        else
          "не удалось учесть предпочтительное время"
        end
        "В опубликованном расписании #{detail} из утверждённого пожелания преподавателя. Это мягкое замечание, а не ошибка."
      end

      def exception_dates(db, rows, group_semester_ids, group_ids, semester_ranges)
        event_ids = rows.map(&:id)
        dates = rows.filter_map(&:specific_date)
        if event_ids.any?
          db[:event_transfers].where(schedule_event_id: event_ids).all.each do |transfer|
            dates << transfer[:original_date] << transfer[:new_date]
          end
        end
        if group_ids.any?
          db[:weekday_transfers].where(Sequel.|({ student_group_id: group_ids }, { student_group_id: nil }))
            .select_map(:transfer_date).each { |date| dates << date }
        end
        makeup_dates = []
        if semester_ranges.any?
          bounds = semester_ranges.values.map(&:first).min..semester_ranges.values.map(&:last).max
          db[:holidays].where(Sequel.|({ holiday_date: bounds }, { makeup_date: bounds }))
            .select_map([:holiday_date, :makeup_date]).each do |source, makeup|
              dates << source << makeup
              makeup_dates << makeup if makeup
            end
        end
        used_room_ids = rows.flat_map { |row| room_ids(row) }.uniq
        if used_room_ids.any?
          db[:room_reservations].where(status: "active", room_id: used_room_ids)
            .select_map(:reserved_date).each { |date| dates << date }
        end
        if group_semester_ids.any?
          db[:student_group_semester_periods]
            .where(student_group_semester_id: group_semester_ids)
            .where(period_kind: APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS)
            .all.each do |period|
              (period[:start_date]..period[:end_date]).each { |date| dates << date }
            end
        end
        dates.compact.uniq.select do |date|
          makeup_dates.include?(date) || semester_ranges.any? { |_id, (start_date, end_date)| date >= start_date && date <= end_date }
        end.sort
      end

      def room_capacity_findings(db, rows, target_ids, batches)
        used_room_ids = rows.flat_map { |row| room_ids(row) }.uniq
        group_semester_ids = rows.map(&:group_semester_id).compact.uniq
        room_capacities = db[:rooms].where(id: used_room_ids).select(:id, :capacity)
          .to_h { |row| [row[:id], row[:capacity]&.to_i] }
        group_sizes = db[:student_group_semesters].where(id: group_semester_ids)
          .select(:id, :students_now).to_h { |row| [row[:id], row[:students_now].to_i] }
        batches_by_id = rows.group_by { |row| batches[row.id] || "event-#{row.id}" }
        checked = Set.new

        rows.filter_map do |row|
          next unless target_ids.include?(row.id)

          batch_key = batches[row.id] || "event-#{row.id}"
          next unless checked.add?(batch_key)

          siblings = Array(batches_by_id[batch_key]).select do |candidate|
            candidate.time_slot_id == row.time_slot_id && candidate.day_of_week == row.day_of_week &&
              candidate.specific_date == row.specific_date && candidate.week_type_id == row.week_type_id
          end
          group_ids = siblings.map(&:group_semester_id).compact.uniq
          next if group_ids.empty? || group_ids.any? { |id| group_sizes[id].to_i <= 0 }

          student_count = group_ids.sum { |id| group_sizes.fetch(id) }
          room_ids_for_batch = siblings.flat_map { |candidate| room_ids(candidate) }.uniq
          capacities = room_ids_for_batch.map { |room_id| room_capacities[room_id] }
          next if capacities.empty? || capacities.any?(&:nil?) || capacities.sum >= student_count

          finding("ROOM_CAPACITY", siblings.map(&:id), date: row.specific_date).merge(
            room_ids: room_ids_for_batch, room_capacity: capacities.sum, student_count:,
            message: "Вместимость аудитории (#{capacities.sum} мест) меньше численности студентов (#{student_count})."
          )
        end
      end

      def finding(code, ids, date: nil)
        { code:, severity: "error", event_ids: ids, date: }
      end

      def teacher_ids(row)
        Array(row.teachers).filter_map { |teacher| teacher["id"]&.to_i }.uniq
      end

      def room_ids(row)
        ([row.room_id] + Array(row.additional_rooms).map { |room| room["id"] }).filter_map { |id| id&.to_i }.uniq
      end

      def subgroup_overlap?(left, right)
        left.subgroup_number.to_i.zero? || right.subgroup_number.to_i.zero? ||
          left.subgroup_number.to_i == right.subgroup_number.to_i
      end

      def overlap?(left, right)
        return false if left.nil? || right.nil?
        return left == right if APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(left) ||
                                APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(right)

        left == right || left == "both" || right == "both"
      end
    end
  end
end
