# frozen_string_literal: true

require "api_geteway/week_parity"

module APIGeteway
  module Queries
    ScheduleGridRow = Struct.new(
      :id, :event_batch_id, :day_of_week, :specific_date, :subgroup_number, :status, :is_manual_change,
      :load_requirement_id,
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
      # Rooms BEYOND the primary one (schedule_events.room_id, exposed above as
      # room_id/room_name/room_number). Empty for the overwhelming majority of
      # events; see the create_event_rooms migration for why the split exists.
      :additional_rooms,
      keyword_init: true
    )

    # Slice-agnostic PORO that builds the canonical schedule grid.
    #
    # Receives a ROM relation (schedule_events) as a constructor argument so that
    # each slice can inject its own slice-local relation — ROM relations are
    # scoped to the slice container and cannot be resolved globally.
    #
    # Aliases used (stable across all callers):
    #   et  = event_teachers, tok = teacher_on_kafedras, t   = teachers
    #   slr = study_load_requirements, cs  = curriculum_streams
    #   sgs = student_group_semesters,  sem = semesters
    #   sg  = student_groups,            sp  = specialities
    #   kaf = kafedras
    #   sub = subjects,  ts  = time_slots, wt  = week_types
    #   rm  = rooms,     at  = activity_types
    class ScheduleGrid
      def initialize(schedule_events)
        @schedule_events = schedule_events
      end

      # Returns the schedule grid for an entire faculty in a semester.
      def for_faculty_in_semester(faculty_id:, semester_id:)
        rows_from(
          grid_query.where(
            Sequel[:kaf][:faculty_id]     => faculty_id.to_i,
            Sequel[:sgs][:semester_id]    => semester_id.to_i
          )
        )
      end

      def for_semester(semester_id:)
        rows_from(grid_query.where(Sequel[:sgs][:semester_id] => semester_id.to_i))
      end

      # Returns the schedule grid for a single kafedra in a semester.
      def for_kafedra_in_semester(kafedra_id:, semester_id:)
        rows_from(
          grid_query.where(
            Sequel[:kaf][:id]          => kafedra_id.to_i,
            Sequel[:sgs][:semester_id] => semester_id.to_i
          )
        )
      end

      # Returns the schedule grid for a single teacher across all their groups in a semester.
      # The left-joins for teacher aggregation remain intact; we restrict events to those
      # that include this teacher via a sub-select on event_teachers.
      def for_teacher_in_semester(teacher_id:, semester_id:)
        teacher_event_ids = schedule_events.dataset.naked
          .join(Sequel[:event_teachers].as(:et_f),    Sequel[:et_f][:event_id]            => Sequel[:schedule_events][:id])
          .join(Sequel[:teacher_on_kafedras].as(:tok_f), Sequel[:tok_f][:id]              => Sequel[:et_f][:teacher_on_kafedra_id])
          .join(Sequel[:study_load_requirements].as(:slr_f), Sequel[:slr_f][:id]         => Sequel[:schedule_events][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs_f),       Sequel[:cs_f][:id]          => Sequel[:slr_f][:stream_id])
          .join(Sequel[:student_group_semesters].as(:sgs_f), Sequel[:sgs_f][:id]         => Sequel[:cs_f][:group_semester_id])
          .where(
            Sequel[:tok_f][:teacher_id]    => teacher_id.to_i,
            Sequel[:sgs_f][:semester_id]   => semester_id.to_i
          )
          .select(Sequel[:schedule_events][:id])
          .all.map { |r| r[:id] }

        return [] if teacher_event_ids.empty?

        rows_from(grid_query.where(Sequel[:schedule_events][:id] => teacher_event_ids))
      end

      # Hydrate a bounded set of event templates without loading unrelated groups.
      def for_event_ids(event_ids:)
        ids = Array(event_ids).map(&:to_i).select(&:positive?).uniq
        return [] if ids.empty?

        rows_from(grid_query.where(Sequel[:schedule_events][:id] => ids))
      end

      # Returns the schedule grid for a single student-group-semester.
      def for_group_semester(group_semester_id:)
        rows_from(
          grid_query.where(Sequel[:sgs][:id] => group_semester_id.to_i)
        )
      end

      # Returns recurrence templates for many group-semesters in one query.
      def for_group_semesters(group_semester_ids:)
        ids = Array(group_semester_ids).map(&:to_i).uniq
        return [] if ids.empty?

        rows_from(grid_query.where(Sequel[:sgs][:id] => ids))
      end

      # Returns the schedule grid for one group-semester restricted to a set of
      # week-type CODES. Backs the builder's period buttons: the ordinary semester
      # grid is ["even","odd","both"], while a lecture week / credit week / exam
      # session is that period's own single code, so each period edits its own
      # timetable instead of overwriting the regular one.
      def for_group_semester_by_week_codes(group_semester_id:, week_type_codes:)
        rows_from(
          grid_query
            .where(Sequel[:sgs][:id] => group_semester_id.to_i)
            .where(Sequel[:wt][:code] => Array(week_type_codes))
        )
      end

      # Returns the schedule for a single student-group-semester on one calendar date:
      # the recurring templates whose weekday and week-type parity match, plus the
      # one-off events pinned to that exact date.
      def for_group_semester_on_date(group_semester_id:, date:)
        rows_from(
          grid_query
            .where(Sequel[:sgs][:id] => group_semester_id.to_i)
            .where(occurrence_scope(date))
        )
      end

      # Returns the occupancy grid for a specific room in a semester.
      def for_room_in_semester(room_id:, semester_id:)
        rows_from(
          grid_query
            .where(room_scope(room_id))
            .where(Sequel[:sgs][:semester_id] => semester_id.to_i)
        )
      end

      # Returns the schedule grid for a single teacher on one weekday, limited to the
      # week-type codes active on that date (parity code + "both"). semester_id is an
      # optional extra scope — semesters carry no calendar dates, so it cannot be
      # derived from the date server-side.
      def for_teacher_on_day(teacher_id:, day_of_week:, week_type_codes:, semester_id: nil, date: nil)
        teacher_event_ids = schedule_events.dataset.naked
          .join(Sequel[:event_teachers].as(:et_f),           Sequel[:et_f][:event_id]  => Sequel[:schedule_events][:id])
          .join(Sequel[:teacher_on_kafedras].as(:tok_f),     Sequel[:tok_f][:id]       => Sequel[:et_f][:teacher_on_kafedra_id])
          .join(Sequel[:study_load_requirements].as(:slr_f), Sequel[:slr_f][:id]       => Sequel[:schedule_events][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs_f),       Sequel[:cs_f][:id]        => Sequel[:slr_f][:stream_id])
          .join(Sequel[:student_group_semesters].as(:sgs_f), Sequel[:sgs_f][:id]       => Sequel[:cs_f][:group_semester_id])
          .where(Sequel[:tok_f][:teacher_id] => teacher_id.to_i)
          .then { |q| semester_id ? q.where(Sequel[:sgs_f][:semester_id] => semester_id.to_i) : q }
          .select(Sequel[:schedule_events][:id])
          .all.map { |r| r[:id] }

        return [] if teacher_event_ids.empty?

        scope = grid_query.where(Sequel[:schedule_events][:id] => teacher_event_ids)
        scope = if date
          scope.where(occurrence_scope(date))
        else
          scope.where(
            Sequel[:schedule_events][:day_of_week] => day_of_week.to_i,
            Sequel[:wt][:code]                     => Array(week_type_codes)
          )
        end
        rows_from(scope)
      end

      # Returns the occupancy grid for a room on one weekday, limited to the
      # week-type codes active on that date (parity code + "both").
      def for_room_on_day(room_id:, day_of_week:, week_type_codes:, semester_id: nil, date: nil)
        scope = grid_query.where(room_scope(room_id))
        scope = if date
          scope.where(occurrence_scope(date))
        else
          scope.where(
            Sequel[:schedule_events][:day_of_week] => day_of_week.to_i,
            Sequel[:wt][:code]                     => Array(week_type_codes)
          )
        end
        scope = scope.where(Sequel[:sgs][:semester_id] => semester_id.to_i) if semester_id
        rows_from(scope)
      end

      # Returns all schedule events in a specific room at a specific day/parity/time_slot.
      # Returns Array<ScheduleGridRow> — may be multiple rows for subgroups.
      #
      # Matches on week-type CODES, not a single week_type_id. Resolving a wall-clock
      # time yields only "even" or "odd", so an exact-id match silently excluded every
      # event scheduled for "both" weeks — i.e. most of them — and made the "what's on
      # now" endpoints answer "nothing" while a class was actually running.
      def for_room_cell(room_id:, day_of_week:, week_type_codes:, time_slot_id:)
        rows_from(
          grid_query.where(room_scope(room_id)).where(
            Sequel[:schedule_events][:day_of_week]   => day_of_week,
            Sequel[:wt][:code]                       => Array(week_type_codes),
            Sequel[:schedule_events][:time_slot_id]  => time_slot_id
          )
        )
      end

      # Returns all schedule events for a group_semester at a specific day/parity/time_slot.
      # Matches on week-type codes for the same reason as for_room_cell above.
      def for_group_cell(group_semester_id:, day_of_week:, week_type_codes:, time_slot_id:)
        rows_from(
          grid_query.where(
            Sequel[:sgs][:id]                        => group_semester_id.to_i,
            Sequel[:schedule_events][:day_of_week]   => day_of_week,
            Sequel[:wt][:code]                       => Array(week_type_codes),
            Sequel[:schedule_events][:time_slot_id]  => time_slot_id
          )
        )
      end

      private

      attr_reader :schedule_events

      # A room is "used by" an event when it is the event's PRIMARY room
      # (schedule_events.room_id) OR one of its additional rooms (event_rooms).
      # Occupancy and double-booking checks must see both, or a room attached as a
      # secondary room would read as free while a class is actually running in it.
      def room_scope(room_id)
        rid = room_id.to_i
        Sequel.|(
          { Sequel[:rm][:id] => rid },
          Sequel.lit(
            "EXISTS (SELECT 1 FROM event_rooms er WHERE er.event_id = schedule_events.id AND er.room_id = ?)",
            rid
          )
        )
      end

      # Matches every schedule_events row that actually happens on `date`: the recurring
      # templates on that weekday under an active week-type code, plus the one-off rows
      # pinned to the date itself. `wt` is grid_query's week_types join alias.
      def occurrence_scope(date)
        day = date.is_a?(Date) ? date : Date.parse(date.to_s)
        Sequel.|(
          { Sequel[:schedule_events][:specific_date] => day },
          Sequel.&(
            { Sequel[:schedule_events][:specific_date] => nil,
              Sequel[:schedule_events][:day_of_week]   => APIGeteway::WeekParity.day_of_week(day) },
            { Sequel[:wt][:code] => APIGeteway::WeekParity.codes_for(day) }
          )
        )
      end

      # Builds the canonical schedule grid Sequel dataset with all required joins,
      # GROUP BY, and SELECT list — but without any WHERE clause. Callers add their
      # own `.where(...)` filter and then pass the result to `rows_from`.
      def grid_query
        schedule_events.dataset.naked
          .left_join(Sequel[:event_teachers].as(:et),       Sequel[:et][:event_id]               => Sequel[:schedule_events][:id])
          .left_join(Sequel[:teacher_on_kafedras].as(:tok),  Sequel[:tok][:id]                   => Sequel[:et][:teacher_on_kafedra_id])
          .left_join(Sequel[:teachers].as(:t),               Sequel[:t][:id]                     => Sequel[:tok][:teacher_id])
          .join(Sequel[:study_load_requirements].as(:slr),   Sequel[:slr][:id]                   => Sequel[:schedule_events][:load_requirement_id])
          .join(Sequel[:curriculum_streams].as(:cs),         Sequel[:cs][:id]                    => Sequel[:slr][:stream_id])
          .join(Sequel[:student_group_semesters].as(:sgs),   Sequel[:sgs][:id]                   => Sequel[:cs][:group_semester_id])
          .join(Sequel[:semesters].as(:sem),                 Sequel[:sem][:id]                   => Sequel[:sgs][:semester_id])
          .join(Sequel[:student_groups].as(:sg),             Sequel[:sg][:id]                    => Sequel[:sgs][:group_id])
          .join(Sequel[:specialities].as(:sp),               Sequel[:sp][:id]                    => Sequel[:sg][:speciality_id])
          .join(Sequel[:kafedras].as(:kaf),                  Sequel[:kaf][:id]                   => Sequel[:cs][:kafedra_id])
          .join(Sequel[:subjects].as(:sub),                  Sequel[:sub][:id]                   => Sequel[:cs][:subject_id])
          .join(Sequel[:time_slots].as(:ts),                 Sequel[:ts][:id]                    => Sequel[:schedule_events][:time_slot_id])
          .join(Sequel[:week_types].as(:wt),                 Sequel[:wt][:id]                    => Sequel[:schedule_events][:week_type_id])
          .left_join(Sequel[:rooms].as(:rm),                 Sequel[:rm][:id]                    => Sequel[:schedule_events][:room_id])
          .join(Sequel[:activity_types].as(:at),             Sequel[:at][:id]                    => Sequel[:slr][:activity_type_id])
          .group(
            Sequel[:schedule_events][:id],
            Sequel[:schedule_events][:event_batch_id],
            Sequel[:schedule_events][:day_of_week],
            Sequel[:schedule_events][:specific_date],
            Sequel[:schedule_events][:subgroup_number],
            Sequel[:schedule_events][:status],
            Sequel[:schedule_events][:is_manual_change],
            Sequel[:schedule_events][:load_requirement_id],
            Sequel[:ts][:id], Sequel[:ts][:start_time], Sequel[:ts][:end_time],
            Sequel[:wt][:id], Sequel[:wt][:name],
            Sequel[:rm][:id], Sequel[:rm][:name], Sequel[:rm][:number],
            Sequel[:sub][:id], Sequel[:sub][:name], Sequel[:sub][:short_name],
            Sequel[:sg][:id], Sequel[:sg][:year_of_admission], Sequel[:sg][:funding_basis],
            Sequel[:sgs][:id],
            Sequel[:sp][:id], Sequel[:sp][:name],
            Sequel[:kaf][:id], Sequel[:kaf][:name],
            Sequel[:at][:id], Sequel[:at][:name],
            Sequel[:sem][:start_year]
          )
          .select(
            Sequel[:schedule_events][:id],
            Sequel[:schedule_events][:event_batch_id],
            Sequel[:schedule_events][:day_of_week],
            Sequel[:schedule_events][:specific_date],
            Sequel[:schedule_events][:subgroup_number],
            Sequel[:schedule_events][:status],
            Sequel[:schedule_events][:is_manual_change],
            Sequel[:schedule_events][:load_requirement_id],
            Sequel[:ts][:id].as(:time_slot_id),
            Sequel[:ts][:start_time].as(:time_slot_start_time),
            Sequel[:ts][:end_time].as(:time_slot_end_time),
            Sequel[:wt][:id].as(:week_type_id),
            Sequel[:wt][:name].as(:week_type_name),
            Sequel[:rm][:id].as(:room_id),
            Sequel[:rm][:name].as(:room_name),
            Sequel[:rm][:number].as(:room_number),
            Sequel[:sub][:id].as(:subject_id),
            Sequel[:sub][:name].as(:subject_name),
            Sequel[:sub][:short_name].as(:subject_short_name),
            Sequel[:sg][:id].as(:group_id),
            Sequel[:sg][:year_of_admission].as(:group_year_of_admission),
            Sequel[:sgs][:id].as(:group_semester_id),
            Sequel[:kaf][:id].as(:kafedra_id),
            Sequel[:kaf][:name].as(:kafedra_name),
            Sequel[:at][:id].as(:activity_type_id),
            Sequel[:at][:name].as(:activity_type_name),
            Sequel.lit(
              "(sem.start_year - EXTRACT(year FROM sg.year_of_admission)::int + 1)::int"
            ).as(:course),
            Sequel[:sp][:name].as(:speciality_name),
            Sequel.lit("(sp.name || '-' || (sem.start_year - EXTRACT(year FROM sg.year_of_admission)::int + 1)::int::text || CASE WHEN sg.funding_basis = 'paid' THEN '2' ELSE '1' END)").as(:group_display_name),
            Sequel.lit(%(
              COALESCE(json_agg(DISTINCT jsonb_build_object(
                'id', t.id,
                'last_name', t.last_name,
                'first_name', t.first_name,
                'middle_name', t.middle_name,
                'teacher_on_kafedra_id', tok.id,
                'event_teacher_id', et.id
              )) FILTER (WHERE t.id IS NOT NULL), '[]'::json)
            )).as(:teachers_json),
            # Correlated subquery rather than another LEFT JOIN: joining event_rooms
            # would multiply the grouped rows and change the cardinality the teacher
            # json_agg above depends on. This stays outside the GROUP BY entirely.
            Sequel.lit(%(
              COALESCE((
                SELECT json_agg(jsonb_build_object('id', r2.id, 'name', r2.name, 'number', r2.number)
                                ORDER BY r2.id)
                FROM event_rooms er
                JOIN rooms r2 ON r2.id = er.room_id
                WHERE er.event_id = schedule_events.id
              ), '[]'::json)
            )).as(:additional_rooms_json)
          )
          .order(
            Sequel[:schedule_events][:day_of_week],
            Sequel[:ts][:start_time],
            Sequel[:wt][:id]
          )
      end

      # Executes a grid_query dataset and maps raw rows to ScheduleGridRow structs.
      def rows_from(dataset)
        dataset.all.map do |row|
          teachers_raw = row[:teachers_json]
          teachers = teachers_raw.is_a?(String) ? JSON.parse(teachers_raw) : Array(teachers_raw)
          rooms_raw = row[:additional_rooms_json]
          additional_rooms = rooms_raw.is_a?(String) ? JSON.parse(rooms_raw) : Array(rooms_raw)
          ScheduleGridRow.new(
            **row.except(:teachers_json, :additional_rooms_json),
            teachers: teachers,
            additional_rooms: additional_rooms
          )
        end
      end
    end
  end
end
