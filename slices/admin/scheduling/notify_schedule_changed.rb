# frozen_string_literal: true

module Admin
  module Scheduling
    # Resolves the owning faculty for a load_requirement and enqueues an outbox event
    # on channel "schedule.load.faculty.<faculty_id>".
    # Call this INSIDE a DB transaction alongside the schedule_event write.
    # Also does a best-effort inline redis.publish for low latency.
    class NotifyScheduleChanged
      include Deps[
        outbox:                  "repos.event_outbox_repo",
        redis:                   "redis",
        study_load_requirements: "relations.study_load_requirements",
        curriculum_streams:      "relations.curriculum_streams",
        kafedras:                "relations.kafedras",
        student_group_semesters: "relations.student_group_semesters"
      ]

      CHANNEL_PREFIX = "schedule.load.faculty"

      # @param load_requirement_id [Integer]
      # @param semester_id         [Integer]
      # @param change              [Symbol] :created | :updated | :destroyed
      def enqueue_for(load_requirement_id:, semester_id:, change:)
        faculty_id = resolve_faculty_id(load_requirement_id)
        return unless faculty_id

        channel = "#{CHANNEL_PREFIX}.#{faculty_id}"
        payload = {
          load_requirement_id: load_requirement_id,
          semester_id:         semester_id,
          faculty_id:          faculty_id,
          change:              change.to_s
        }

        outbox.enqueue(channel: channel, payload: payload)

        begin
          redis.publish(channel, payload.to_json)
        rescue StandardError
          # Best-effort inline publish — relay is the durable fallback
        end
      end

      # Resolves semester_id from load_requirement_id.
      # @param load_requirement_id [Integer]
      # @return [Integer, nil]
      def semester_id_for(load_requirement_id)
        req = study_load_requirements.where(id: load_requirement_id).one
        return nil unless req

        stream = curriculum_streams.where(id: req.respond_to?(:stream_id) ? req.stream_id : req[:stream_id]).one
        return nil unless stream

        gsi_id = stream.respond_to?(:group_semester_id) ? stream.group_semester_id : stream[:group_semester_id]
        gss    = student_group_semesters.where(id: gsi_id).one
        gss&.respond_to?(:semester_id) ? gss.semester_id : gss&.[](:semester_id)
      end

      private

      def resolve_faculty_id(load_requirement_id)
        req = study_load_requirements.where(id: load_requirement_id).one
        return nil unless req

        stream = curriculum_streams.where(id: req.respond_to?(:stream_id) ? req.stream_id : req[:stream_id]).one
        return nil unless stream

        kaf_id = stream.respond_to?(:kafedra_id) ? stream.kafedra_id : stream[:kafedra_id]
        kaf    = kafedras.where(id: kaf_id).one
        kaf&.respond_to?(:faculty_id) ? kaf.faculty_id : kaf&.[](:faculty_id)
      end
    end
  end
end
