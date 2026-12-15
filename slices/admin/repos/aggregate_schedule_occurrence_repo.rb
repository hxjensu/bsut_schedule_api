# frozen_string_literal: true

require "set"
require "api_geteway/queries/schedule_occurrences"

module Admin
  module Repos
    # Staff aggregate timetable reads. This deliberately builds on the shared
    # occurrence engine rather than the legacy semester schedule grid so dated
    # transfers, cancellations, holidays, and weekday-transfer overlays remain
    # identical to the group and teacher schedule surfaces.
    class AggregateScheduleOccurrenceRepo < Admin::DB::Repo
      def faculty_exists?(faculty_id)
        faculties.dataset.where(id: faculty_id.to_i).count.positive?
      end

      def faculty_id_for_kafedra(kafedra_id)
        kafedras.dataset.where(id: kafedra_id.to_i).get(:faculty_id)&.to_i
      end

      def window_for_faculty(faculty_id:, anchor:)
        group_semester_ids = context_dates(anchor).flat_map do |date|
          semester_resolver.active_for_faculty(faculty_id: faculty_id, date: date).map { |row| row[:group_semester_id] }
        end.uniq
        makeup_ids = schedule_events.dataset.naked.db[:student_group_semesters]
          .join(:student_groups, id: :group_id)
          .join(:specialities, id: Sequel[:student_groups][:speciality_id])
          .where(Sequel[:student_group_semesters][:id] => calendar_group_semester_ids(anchor),
                 Sequel[:specialities][:faculty_id] => faculty_id.to_i)
          .select_map(Sequel[:student_group_semesters][:id])
        group_semester_ids |= makeup_ids
        window_for_group_semesters(group_semester_ids: group_semester_ids, anchor: anchor)
      end

      def window_for_university(anchor:)
        scheduled_ids = schedule_presence.group_semester_ids
        group_semester_ids = context_dates(anchor).flat_map do |date|
          semester_resolver.active_group_semester_ids(date)
            .where(student_group_semester_id: scheduled_ids).select_map(:student_group_semester_id)
        end.uniq
        group_semester_ids |= calendar_group_semester_ids(anchor)
        window_for_group_semesters(group_semester_ids: group_semester_ids, anchor: anchor)
      end

      def window_for_kafedra(kafedra_id:, anchor:)
        group_semester_ids = context_dates(anchor).flat_map do |date|
          semester_resolver.active_for_kafedra(kafedra_id: kafedra_id, date: date)
        end.uniq
        group_semester_ids |= calendar_group_semester_ids(anchor)
        window = window_for_group_semesters(group_semester_ids: group_semester_ids, anchor: anchor)
        scope_window_to_kafedra(window, kafedra_id)
      end

      private

      def window_for_group_semesters(group_semester_ids:, anchor:)
        return empty_window(anchor) if group_semester_ids.empty?

        window = occurrences.for_group_semesters(group_semester_ids: group_semester_ids, anchor: anchor)
        clip_to_semester_bounds(window, group_semester_ids, anchor)
      end

      def occurrences
        @occurrences ||= APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
      end

      def schedule_presence
        @schedule_presence ||= APIGeteway::Queries::SchedulePresence.new(schedule_events)
      end

      def semester_resolver
        @semester_resolver ||= APIGeteway::Queries::SemesterResolver.new(schedule_events)
      end

      def context_dates(anchor)
        [to_date(anchor), *makeup_source_dates(anchor)].uniq
      end

      def makeup_source_dates(anchor)
        bounds = APIGeteway::WeekParity.window(to_date(anchor), weeks: 2)
        schedule_events.dataset.naked.db[:holidays]
          .where(makeup_date: bounds[:start_date]..bounds[:end_date]).select_map(:holiday_date)
      end

      def calendar_group_semester_ids(anchor)
        ids = makeup_source_dates(anchor).flat_map do |date|
          occurrences.holiday_source_group_semester_ids(date: date)
        end
        (ids + occurrences.dated_group_semester_ids(anchor: anchor)).uniq
      end

      def empty_window(anchor)
        anchor_date = to_date(anchor)
        bounds = APIGeteway::WeekParity.window(anchor_date, weeks: 2)
        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: anchor_date, start_date: bounds[:start_date], end_date: bounds[:end_date],
          weeks: bounds[:weeks], occurrences: [], transfers: [], holidays: []
        )
      end

      # A multi-group aggregate may span semester windows with different bounds.
      # Clip each occurrence using its own group-semester range, while retaining a
      # transfer when either endpoint belongs to one of those ranges.
      def clip_to_semester_bounds(window, group_semester_ids, anchor)
        dates = context_dates(anchor)
        ranges = group_semester_ids.each_with_object({}) do |id, result|
          result[id] = dates.filter_map do |date|
            context = semester_resolver.resolve_group_semester(group_semester_id: id, date: date)
            (context.start_date..context.end_date) if context
          end
        end
        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: window.anchor_date, start_date: window.start_date, end_date: window.end_date,
          weeks: window.weeks,
          occurrences: window.occurrences.select do |occurrence|
            %w[moved_in holiday_makeup cancelled].include?(occurrence.state) ||
              (range_for(ranges, occurrence) || []).any? { |range| range.cover?(occurrence.date) }
          end,
          transfers: window.transfers.select { |transfer| transfer_in_ranges?(transfer, ranges.values.flatten) },
          holidays: window.holidays
        )
      end

      def range_for(ranges, occurrence)
        ranges[occurrence.group_semester_id]
      end

      def transfer_in_ranges?(transfer, ranges)
        ranges.any? do |range|
          (transfer.original_date && range.cover?(transfer.original_date)) ||
            (transfer.new_date && range.cover?(transfer.new_date))
        end
      end

      # A group-semester can contain streams owned by several departments. The
      # resolver identifies candidate group-semesters, then this final ownership
      # filter prevents another department's lessons (and their transfers) leaking
      # into the aggregate result.
      def scope_window_to_kafedra(window, kafedra_id)
        event_ids = event_ids_for_kafedra(kafedra_id)
        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: window.anchor_date, start_date: window.start_date, end_date: window.end_date,
          weeks: window.weeks,
          occurrences: window.occurrences.select { |occurrence| occurrence.kafedra_id.to_i == kafedra_id.to_i },
          transfers: window.transfers.select { |transfer| event_ids.include?(transfer.schedule_event_id.to_i) },
          holidays: window.holidays
        )
      end

      def event_ids_for_kafedra(kafedra_id)
        schedule_events.dataset.naked
          .join(:study_load_requirements, id: Sequel[:schedule_events][:load_requirement_id])
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .where(Sequel[:curriculum_streams][:kafedra_id] => kafedra_id.to_i)
          .select_map(Sequel[:schedule_events][:id])
          .to_set
      end

      def to_date(value)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      end
    end
  end
end
