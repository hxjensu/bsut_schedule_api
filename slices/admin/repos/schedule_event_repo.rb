# frozen_string_literal: true

require "api_geteway/queries/schedule_grid"
require "api_geteway/queries/occurrence_filter"
require "api_geteway/queries/schedule_occurrences"

module Admin
  module Repos
    # Backward-compat alias — real struct lives in shared query layer.
    ScheduleGridRow = APIGeteway::Queries::ScheduleGridRow

    class ScheduleEventRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def for_faculty_in_semester(faculty_id:, semester_id:)
        schedule_grid.for_faculty_in_semester(faculty_id: faculty_id, semester_id: semester_id)
      end

      def for_semester(semester_id:)
        schedule_grid.for_semester(semester_id: semester_id)
      end

      def for_kafedra_in_semester(kafedra_id:, semester_id:)
        schedule_grid.for_kafedra_in_semester(kafedra_id: kafedra_id, semester_id: semester_id)
      end

      def for_teacher_in_semester(teacher_id:, semester_id:)
        schedule_grid.for_teacher_in_semester(teacher_id: teacher_id, semester_id: semester_id)
      end

      def for_group_semester(group_semester_id:)
        schedule_grid.for_group_semester(group_semester_id: group_semester_id)
      end

      def for_group_semester_on_date(group_semester_id:, date:)
        schedule_grid.for_group_semester_on_date(group_semester_id: group_semester_id, date: date)
      end

      def occurrences_for_group_semester_on_date(group_semester_id:, date:)
        window = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
          .for_group_semesters(group_semester_ids: [group_semester_id], anchor: date, weeks: 1)
        periods = schedule_events.dataset.naked.db[:student_group_semester_periods]
          .where(student_group_semester_id: group_semester_id).select(:start_date, :end_date).all
        unless periods.empty?
          window.occurrences = window.occurrences.reject do |occurrence|
            occurrence.state == "scheduled" && occurrence.specific_date != occurrence.date &&
              periods.none? { |period| period[:start_date] && period[:end_date] && (period[:start_date]..period[:end_date]).cover?(occurrence.date) }
          end
        end
        window
      end

      def for_room_in_semester(room_id:, semester_id:)
        schedule_grid.for_room_in_semester(room_id: room_id, semester_id: semester_id)
      end

      def for_teacher_on_day(teacher_id:, day_of_week:, week_type_codes:, semester_id: nil, date: nil)
        schedule_grid.for_teacher_on_day(teacher_id: teacher_id, day_of_week: day_of_week, week_type_codes: week_type_codes, semester_id: semester_id, date: date)
      end

      def for_room_on_day(room_id:, day_of_week:, week_type_codes:, semester_id: nil, date: nil)
        schedule_grid.for_room_on_day(room_id: room_id, day_of_week: day_of_week, week_type_codes: week_type_codes, semester_id: semester_id, date: date)
      end

      # @param requirement_ids [Array<Integer>]
      # @param subgroup_number [Integer, nil] nil = all subgroups; 1/2 = specific split subgroup including whole-group lessons; 0 = whole-group only
      def event_breakdown_for(requirement_ids:, subgroup_number: nil)
        return {} if requirement_ids.empty?

        rows = schedule_events.dataset.naked
          .join(:week_types, id: Sequel[:schedule_events][:week_type_id])
          .where(Sequel[:schedule_events][:load_requirement_id] => requirement_ids)
          .then { |q| subgroup_number.nil? ? q : q.where(Sequel[:schedule_events][:subgroup_number] => (subgroup_number.to_i.positive? ? [0, subgroup_number] : 0)) }
          .select(
            Sequel[:schedule_events][:load_requirement_id],
            Sequel[:week_types][:code].as(:week_type_code),
            Sequel.function(:count, Sequel.lit("*")).as(:event_count)
          )
          .group(Sequel[:schedule_events][:load_requirement_id], Sequel[:week_types][:code])
          .unordered
          .all

        rows.each_with_object({}) do |row, acc|
          req_id = row[:load_requirement_id]
          acc[req_id] ||= {}
          acc[req_id][row[:week_type_code]] = row[:event_count].to_i
        end
      end

      def load_one(id)
        schedule_events.by_pk(id).one
      end

      # Call inside a transaction before deriving a partial update.
      def load_one_for_update(id)
        schedule_events.dataset.where(id: id).for_update.first
      end

      # Timetable acceptance and editing share a lock before reading occupancy.
      # PostgreSQL releases it on commit/rollback, including across API processes.
      # Keep this coarse until measured write contention warrants finer locks.
      def with_placement_lock
        transaction do
          schedule_events.dataset.db.get(Sequel.function(:pg_advisory_xact_lock, 1835625579, 1))
          key = :holiday_makeup_placement_depth
          previous_depth = Thread.current[key].to_i
          Thread.current[key] = previous_depth + 1
          begin
            result = yield
            # Nested planner commands share this transaction; validate only once
            # after the complete operation, before its outer transaction commits.
            Admin::Slice["repos.holiday_repo"].validate_makeups! if previous_depth.zero?
            result
          ensure
            Thread.current[key] = previous_depth.zero? ? nil : previous_depth
          end
        end
      end

      # Every row sharing id's event_batch_id, fully hydrated (fetch, not load_one) —
      # a stream lecture's siblings across groups, or just [id] for a lone class.
      # Empty array when id doesn't exist.
      def batch_events(id)
        target = load_one(id)
        return [] unless target

        return [fetch(id)].compact unless target[:event_batch_id]

        ids = schedule_events.dataset.naked.where(event_batch_id: target[:event_batch_id]).select_map(:id)
        ids.map { |i| fetch(i) }.compact
      end

      # Exact candidates for joining an already scheduled stream, scoped to a
      # semester and its workload identity. Assignments are checked separately.
      def matching_stream_candidate_ids(requirement:, day:, time_slot_id:, week_type_id:, room_id:)
        stream = requirement.curriculum_stream
        schedule_events.dataset.naked
          .join(:study_load_requirements, id: Sequel[:schedule_events][:load_requirement_id])
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .join(:student_group_semesters, id: Sequel[:curriculum_streams][:group_semester_id])
          .where(
            Sequel[:student_group_semesters][:semester_id] => stream.student_group_semester.semester_id,
            Sequel[:curriculum_streams][:subject_id] => stream.subject_id,
            Sequel[:curriculum_streams][:kafedra_id] => stream.kafedra_id,
            Sequel[:study_load_requirements][:activity_type_id] => requirement.activity_type_id,
            Sequel[:study_load_requirements][:hours_per_event] => requirement.hours_per_event,
            Sequel[:schedule_events][:day_of_week] => day,
            Sequel[:schedule_events][:time_slot_id] => time_slot_id,
            Sequel[:schedule_events][:week_type_id] => week_type_id,
            Sequel[:schedule_events][:room_id] => room_id,
            Sequel[:schedule_events][:specific_date] => nil,
            Sequel[:schedule_events][:subgroup_number] => 0
          )
          .exclude(Sequel[:schedule_events][:status] => "cancelled")
          .select_map(Sequel[:schedule_events][:id])
      end

      # A dated reservation checks the resolved calendar, including transfers,
      # cancellations, parity and secondary rooms, under the placement lock.
      def any_active_for_room_day_slot?(room_id:, time_slot_id:, day_of_week:, date: nil)
        unless date
          return schedule_events.where(room_id: room_id, time_slot_id: time_slot_id, day_of_week: day_of_week).to_a.any?
        end

        target = schedule_events.dataset.db[:time_slots].where(id: time_slot_id.to_i).first
        return false unless target

        window = APIGeteway::Queries::ScheduleOccurrences.new(schedule_events).for_room(room_id: room_id, anchor: date, date: date)
        window.occurrences.any? do |occurrence|
          next false if occurrence.state == "cancelled" || occurrence.status.to_s == "cancelled"

          occurrence.time_slot_id.to_i == time_slot_id.to_i ||
            [occurrence.time_slot_start_time, occurrence.time_slot_end_time].map { |time| time&.strftime("%H:%M:%S") } ==
              [target[:start_time], target[:end_time]].map { |time| time&.strftime("%H:%M:%S") }
        end
      end

      # @param load_requirement_id [Integer]
      # @param subgroup_number [Integer, nil] nil = all subgroups; 1/2 = specific split subgroup
      def existing_events_for(load_requirement_id:, subgroup_number: nil)
        schedule_events.dataset.naked
          .join(:week_types, id: Sequel[:schedule_events][:week_type_id])
          .where(Sequel[:schedule_events][:load_requirement_id] => load_requirement_id)
          .then { |q| subgroup_number.nil? ? q : q.where(Sequel[:schedule_events][:subgroup_number] => (subgroup_number.to_i.positive? ? [0, subgroup_number] : 0)) }
          .select(
            Sequel[:schedule_events][:id],
            Sequel[:schedule_events][:day_of_week],
            Sequel[:schedule_events][:time_slot_id],
            Sequel[:schedule_events][:specific_date],
            Sequel[:schedule_events][:week_type_id],
            Sequel[:week_types][:code].as(:week_type_code),
            Sequel[:schedule_events][:load_requirement_id]
          )
          .all
          .map(&:to_h)
      end

      # Grid for one group-semester scoped to a calendar period. "semester" (or a
      # blank period) means the ordinary parity timetable; the special periods each
      # have a week_types code of the same name.
      def for_group_semester_in_period(group_semester_id:, period_kind:)
        codes = APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period_kind.to_s) ?
                  [period_kind.to_s] : %w[even odd both]
        schedule_grid.for_group_semester_by_week_codes(
          group_semester_id: group_semester_id, week_type_codes: codes
        )
      end

      private

      def aggregate
        schedule_events.combine(
          *paths_to_combine(Admin::Presenters::ScheduleEventPresenter.combine_graph)
        )
      end

      def schedule_grid
        @schedule_grid ||= APIGeteway::Queries::ScheduleGrid.new(schedule_events)
      end
    end
  end
end
