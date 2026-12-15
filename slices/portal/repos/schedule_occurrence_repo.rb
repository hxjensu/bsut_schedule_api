# frozen_string_literal: true

# APIGeteway::Queries::OccurrenceWindow is referenced directly by #empty_window,
# #window_for_teacher's short-circuit and the clipping helpers below. Every other
# path reaches it indirectly through the memoised `occurrences` query object,
# which requires this file itself -- but #empty_window returns BEFORE touching
# `occurrences`, so without this require the constant was never loaded and the
# endpoint raised NameError (500) for exactly the callers with no active
# semester. See GET /public/teachers/:id/schedule.
require "api_geteway/queries/schedule_occurrences"

module Portal
  module Repos
    # Date-resolved schedule windows for the portal. Wraps
    # APIGeteway::Queries::ScheduleOccurrences (occurrence expansion) and
    # APIGeteway::Queries::SemesterResolver (per-group-semester date resolution),
    # each constructed once against this repo's own `schedule_events` relation —
    # following the ScheduleEventRepo / StudentGroupRepo precedent of memoising the
    # query PORO in a private method rather than re-instantiating it per call.
    class ScheduleOccurrenceRepo < Portal::DB::Repo
      # Occurrence window for one student-group-semester over the anchor's
      # current+next week. Does NOT check whether a 'semester' period covers the
      # anchor date — callers that need the D2 "no configured semester" gate use
      # #semester_for first and fall back to #empty_window themselves.
      def window_for_group_semester(group_semester_id:, anchor:)
        window = occurrences.for_group_semester(group_semester_id: group_semester_id, anchor: anchor)
        periods = periods_for(group_semester_id: group_semester_id).select do |period|
          APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period[:period_kind].to_s) && period[:start_date] && period[:end_date]
        end
        extra_ranges = { group_semester_id.to_i => periods.map { |period| period[:start_date]..period[:end_date] } }
        clip_to_semester_bounds(window, semesters_for(group_semester_ids: [group_semester_id], anchor: anchor), extra_ranges: extra_ranges)
      end

      # Occurrence window for a teacher: resolve the group-semesters active for
      # this teacher on the anchor date, then expand only templates that
      # actually list this teacher. An empty resolver result short-circuits to
      # an empty window instead of calling the occurrence engine with no ids.
      def window_for_teacher(teacher_id:, anchor:)
        group_semester_ids = context_dates(anchor).flat_map do |date|
          semester_resolver.active_for_teacher(teacher_id: teacher_id, date: date)
        end.concat(calendar_group_semester_ids(anchor))
          .concat(occurrences.teacher_dated_group_semester_ids(teacher_id: teacher_id, anchor: anchor)).uniq
        return empty_window(anchor) if group_semester_ids.empty?

        window = occurrences.for_teacher(teacher_id: teacher_id, anchor: anchor, group_semester_ids: group_semester_ids)
        clip_to_semester_bounds(window, semesters_for(group_semester_ids: group_semester_ids, anchor: anchor))
      end

      # Occurrence window for a kafedra: union of every schedule-present
      # group-semester taught by the kafedra whose 'semester' period covers the
      # anchor date (design decision D7 — a kafedra spans groups with different
      # semester windows, so there is no single kafedra-level semester).
      #
      # NOTE on a lib/ gap: the design spec's Layer 3 lists
      # ScheduleOccurrences#for_kafedra(kafedra_id:, group_semester_ids:, anchor:)
      # as a filtering sibling of #for_teacher, but the shipped
      # lib/api_geteway/queries/schedule_occurrences.rb has no such method —
      # only #for_group_semester(s)/#for_teacher/#for_room exist. A qualifying
      # group-semester can carry curriculum_streams from SEVERAL kafedras (a
      # group taught partly by kafedra A, partly by kafedra B), so calling
      # #for_group_semesters alone would return that group's ENTIRE schedule
      # for every kafedra query, not just this kafedra's own streams —
      # confirmed live against group_semester_id 513 (kafedra 1 AND kafedra 55
      # both teach it). Since editing lib/ is out of bounds here, this scopes
      # the result down using the kafedra_id ScheduleGridRow/Occurrence already
      # carries internally (curriculum_streams.kafedra_id, see schedule_grid.rb)
      # even though it is deliberately omitted from the public JSON.
      def window_for_kafedra(kafedra_id:, anchor:)
        kid = kafedra_id.to_i
        group_semester_ids = context_dates(anchor).flat_map do |date|
          semester_resolver.active_for_kafedra(kafedra_id: kid, date: date)
        end.concat(calendar_group_semester_ids(anchor)).uniq
        return empty_window(anchor) if group_semester_ids.empty?

        window = occurrences.for_group_semesters(group_semester_ids: group_semester_ids, anchor: anchor)
        window = clip_to_semester_bounds(window, semesters_for(group_semester_ids: group_semester_ids, anchor: anchor))
        scope_window_to_kafedra(window, kid)
      end

      # SemesterContext for one group-semester on the anchor date, or nil when
      # it has no 'semester' period covering that date (D2).
      def semester_for(group_semester_id:, anchor:)
        semester_resolver.resolve_group_semester(group_semester_id: group_semester_id, date: anchor)
      end

      # SemesterContext for each of a set of group-semesters on the anchor date
      # (ids with no covering 'semester' period are silently dropped, not nil-padded).
      def semesters_for(group_semester_ids:, anchor:)
        dates = context_dates(anchor)
        group_semester_ids.flat_map do |id|
          dates.filter_map do |date|
            semester_resolver.resolve_group_semester(group_semester_id: id, date: date)
          end
        end.uniq { |context| [context.group_semester_id, context.start_date, context.end_date] }
      end

      # Every configured period (kind + date range) for a group-semester, for
      # the public period-jump control. Does not check whether a 'semester'
      # period covers any particular date — this lists everything configured,
      # same as the admin builder's period buttons. An id with nothing
      # configured gets an empty array, not a 404 (D2 philosophy: missing
      # configuration is visible, not an error the client special-cases).
      def periods_for(group_semester_id:)
        semester_resolver.periods_for(group_semester_id: group_semester_id.to_i)
      end

      # An OccurrenceWindow with correct meta (anchor/window/weeks) but empty
      # occurrences/transfers/holidays — used both internally (empty resolver
      # result) and by callers implementing the D2 "no configured semester" gate.
      def empty_window(anchor)
        anchor_date = to_date(anchor)
        bounds = APIGeteway::WeekParity.window(anchor_date, weeks: 2)
        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: anchor_date, start_date: bounds[:start_date], end_date: bounds[:end_date],
          weeks: bounds[:weeks], occurrences: [], transfers: [], holidays: []
        )
      end

      private

      def occurrences
        @occurrences ||= APIGeteway::Queries::ScheduleOccurrences.new(schedule_events)
      end

      def semester_resolver
        @semester_resolver ||= APIGeteway::Queries::SemesterResolver.new(schedule_events)
      end

      def to_date(value)
        value.is_a?(Date) ? value : Date.parse(value.to_s)
      end

      # A make-up day may fall after the source semester ends. Include the
      # source semester when finding candidates, without extending normal days.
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

      # Occurrences must not escape the group's own semester window. The 14-day
      # calendar window routinely overruns it — a semester ending mid-week still
      # yields a full following-week bucket — and a class shown after the semester
      # has ended is simply wrong ("расписание на этот семестр").
      #
      # Each occurrence is clipped against ITS OWN group-semester period, not a
      # single shared range: a teacher or kafedra window spans groups whose
      # periods differ, so one global min/max would leak classes from the group
      # with the widest window into the dates of the group with the narrowest.
      #
      # An occurrence whose group_semester_id has no resolved context is kept:
      # that is the D2 "no configured semester" case, which the action gates
      # separately, and silently dropping it here would hide the misconfiguration.
      # Transfers are clipped by date instead, since TransferNotice carries no
      # group_semester_id — a transfer is kept when either endpoint lands inside
      # any active semester range.
      def clip_to_semester_bounds(window, contexts, extra_ranges: {})
        ranges = contexts.each_with_object({}) do |c, h|
          (h[c.group_semester_id] ||= []) << (c.start_date..c.end_date)
        end
        extra_ranges.each { |id, additional| (ranges[id] ||= []).concat(additional) }
        kept = window.occurrences.select do |o|
          group_ranges = ranges[o.group_semester_id] || []
          %w[moved_in holiday_makeup cancelled].include?(o.state) || group_ranges.any? { |range| range.cover?(o.date) }
        end

        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: window.anchor_date, start_date: window.start_date, end_date: window.end_date,
          weeks: window.weeks,
          occurrences: kept,
          transfers: window.transfers.select { |t| in_any_range?(t, ranges.values.flatten) },
          holidays: window.holidays
        )
      end

      def in_any_range?(transfer, ranges)
        ranges.any? do |range|
          (transfer.original_date && range.cover?(transfer.original_date)) ||
            (transfer.new_date && range.cover?(transfer.new_date))
        end
      end

      # Restricts occurrences to this kafedra's own templates, and transfers to
      # those whose schedule_event_id belongs to the same set. This is a
      # best-effort match for transfers: TransferNotice carries no kafedra_id
      # of its own, so a transfer for a template that landed ZERO occurrences
      # anywhere in the window (e.g. moved entirely outside the 14-day range)
      # cannot be attributed to a kafedra here and is dropped rather than
      # risking a cross-kafedra leak.
      def scope_window_to_kafedra(window, kafedra_id)
        kept_occurrences = window.occurrences.select { |o| o.kafedra_id == kafedra_id }
        kept_event_ids = kept_occurrences.map(&:id).to_set

        APIGeteway::Queries::OccurrenceWindow.new(
          anchor_date: window.anchor_date, start_date: window.start_date, end_date: window.end_date,
          weeks: window.weeks,
          occurrences: kept_occurrences,
          transfers: window.transfers.select { |t| kept_event_ids.include?(t.schedule_event_id) },
          holidays: window.holidays
        )
      end
    end
  end
end
