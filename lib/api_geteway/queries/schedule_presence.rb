# frozen_string_literal: true

module APIGeteway
  module Queries
    # Slice-agnostic subquery builder answering "does this entity appear in at least
    # one live schedule_events row?" — public/self-service listing endpoints must never
    # surface a faculty, kafedra, semester, group, teacher or room that has no actual
    # class schedule, regardless of how much unrelated reference data exists.
    #
    # Built directly on the Sequel database rather than ROM relations, since several
    # tables on this chain (curriculum_streams, study_load_requirements, event_teachers)
    # aren't registered as ROM relations in every slice that needs this filter — only a
    # `schedule_events` relation (present in both `portal` and `admin`) is required.
    class SchedulePresence
      def initialize(schedule_events)
        @db = schedule_events.dataset.naked.db
      end

      def faculty_ids
        scheduled_streams
          .join(Sequel[:student_group_semesters].as(:sgs), Sequel[:sgs][:id] => Sequel[:curriculum_streams][:group_semester_id])
          .join(Sequel[:student_groups].as(:sg), Sequel[:sg][:id] => Sequel[:sgs][:group_id])
          .join(Sequel[:specialities].as(:sp), Sequel[:sp][:id] => Sequel[:sg][:speciality_id])
          .select(Sequel[:sp][:faculty_id])
          .distinct
      end

      def kafedra_ids
        scheduled_streams.select(Sequel[:curriculum_streams][:kafedra_id]).distinct
      end

      def semester_ids
        scheduled_streams
          .join(Sequel[:student_group_semesters].as(:sgs), Sequel[:sgs][:id] => Sequel[:curriculum_streams][:group_semester_id])
          .select(Sequel[:sgs][:semester_id])
          .distinct
      end

      def group_semester_ids
        scheduled_streams.select(Sequel[:curriculum_streams][:group_semester_id]).distinct
      end

      def room_ids
        db[:schedule_events].select(:room_id).distinct
      end

      def teacher_ids
        db[:event_teachers]
          .join(Sequel[:teacher_on_kafedras].as(:tok), Sequel[:tok][:id] => Sequel[:event_teachers][:teacher_on_kafedra_id])
          .select(Sequel[:tok][:teacher_id])
          .distinct
      end

      private

      attr_reader :db

      def scheduled_streams
        db[:curriculum_streams]
          .join(Sequel[:study_load_requirements].as(:slr), Sequel[:slr][:stream_id] => Sequel[:curriculum_streams][:id])
          .join(Sequel[:schedule_events].as(:se), Sequel[:se][:load_requirement_id] => Sequel[:slr][:id])
      end
    end
  end
end
