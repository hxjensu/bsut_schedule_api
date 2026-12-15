# frozen_string_literal: true

module Admin
  module Repos
    class EventTeacherRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def count_for_event(event_id)
        event_teachers.where(event_id: event_id.to_i).count
      end

      def ids_for_event(event_id)
        event_teachers.where(event_id: event_id.to_i).to_a.map { |row| row[:teacher_on_kafedra_id].to_i }
      end

      def replace_for_event(event_id:, teacher_on_kafedra_ids:)
        event_teachers.where(event_id: event_id.to_i).delete
        teacher_on_kafedra_ids.map(&:to_i).uniq.each do |teacher_on_kafedra_id|
          create(event_id: event_id.to_i, teacher_on_kafedra_id:)
        end
      end

      def find_with_teachers(id, semester_id:, day_of_week:)
        query = with_combined.join(:schedule_events, id: :event_id)
        query = query.where(schedule_events[:day_of_week] => day_of_week) unless day_of_week.nil?
        query
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .where(curriculum_streams[:semester_id] => semester_id)
          .join(:teacher_on_kafedras, Sequel[:teacher_on_kafedras][:teacher_id] => id)
          .order(curriculum_streams[:kafedra_id], schedule_events[:week_type_id])
          .to_a
      end

      def find_with_kafedras(kafedra_id:, semester_id:, day_of_week:)
        with_combined.join(:schedule_events, id: :event_id)
          .where(schedule_events[:day_of_week] => day_of_week)
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .where(curriculum_streams[:semester_id] => semester_id)
          .where(curriculum_streams[:kafedra_id] => kafedra_id)
          .join(:teacher_on_kafedras, Sequel[:teacher_on_kafedras][:teacher_id] => :teacher_id)
          .order(teacher_on_kafedras[:id])
          .to_a
      end

      def find_by_group(group_semester_id:, semester_id:)
        with_combined.join(:schedule_events, id: :event_id)
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .where(curriculum_streams[:semester_id] => semester_id)
          .where(curriculum_streams[:group_semester_id] => group_semester_id)
          .join(:teacher_on_kafedras, Sequel[:teacher_on_kafedras][:teacher_id] => :teacher_id)
          .order(teacher_on_kafedras[:id])
          .to_a
      end

      private

      def with_combined
        event_teachers.combine(
          :schedule_event => [
            :room,
            { :study_load_requirement => [
              { :curriculum_stream => [
                :subject,
                :student_group_semester,
                :kafedra
              ] }
            ] },
            :time_slot,
            :week_type
          ]
        )
      end
    end
  end
end
