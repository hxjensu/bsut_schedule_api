# frozen_string_literal: true

require "digest"
require "json"

module Admin
  module Scheduling
    class BuildTeacherPreferenceContext
      include Deps[
        requirements: "repos.study_load_requirement_repo",
        assignments: "repos.teaching_assignment_repo",
        constraints: "repos.teacher_time_constraint_repo",
        time_slots: "relations.time_slots",
        week_types: "relations.week_types"
      ]

      DAYS = { 1 => "monday", 2 => "tuesday", 3 => "wednesday", 4 => "thursday", 5 => "friday", 6 => "saturday" }.freeze
      WEEK_TYPES = %w[both even odd].freeze

      def call(teacher_id:, semester_id:)
        owned_requirements = requirements.by_teacher(teacher_id: teacher_id.to_i, semester_id: semester_id.to_i)
        requirement_ids = owned_requirements.map { |row| value(row, :id).to_i }.uniq
        assignments_by_requirement = assignments.for_requirements(requirement_ids:)

        requirements_data = owned_requirements.map do |row|
          id = value(row, :id).to_i
          stream = value(row, :curriculum_stream)
          subject = value(stream, :subject)
          activity = value(row, :activity_type)
          team_ids = Array(assignments_by_requirement[id]).filter_map do |assignment|
            value(value(assignment, :teacher_on_kafedra), :teacher_id)&.to_s
          end.uniq
          activity_label = [value(activity, :name), value(activity, :short_name)].compact.map(&:to_s)
            .reject(&:empty?).uniq.join(" · ")
          { key: id.to_s, subject: value(subject, :name).to_s, activity: activity_label, teachers: team_ids }
        end

        slots = time_slots.order(:call_number).to_a.to_h do |row|
          [value(row, :id).to_i, "p#{value(row, :call_number).to_i}"]
        end
        week_types_by_id = week_types.to_a.to_h do |row|
          [value(row, :id).to_i, value(row, :code).to_s]
        end
        profile = constraints.for_teacher_and_semester(teacher_id:, semester_id:).filter_map do |row|
          availability = value(row, :is_available)
          next unless [true, false].include?(availability)

          slot = slots[value(row, :time_slot_id).to_i]
          weekday = DAYS[value(row, :day_of_week).to_i]
          week_type = week_types_by_id[value(row, :week_type_id).to_i]
          next unless slot && weekday && WEEK_TYPES.include?(week_type)

          { key: value(row, :id).to_s, teacher: teacher_id.to_s,
            type: availability ? "available_slot" : "unavailable_slot",
            weekday:, slots: [slot], week_type: }
        end

        { schema_version: 1, requirements: requirements_data, profile_constraints: profile,
          available_slots: slots.values.uniq }
      end

      def fingerprint(data, requirement_id: nil)
        scoped = requirement_id ? data.merge(wish_scope_requirement: requirement_id.to_s) : data
        Digest::SHA256.hexdigest(JSON.generate(canonical(scoped)))
      end

      private

      def value(row, key)
        row.respond_to?(key) ? row.public_send(key) : row&.[](key)
      end

      def canonical(value)
        case value
        when Hash then value.to_h { |key, child| [key.to_s, canonical(child)] }.sort.to_h
        when Array then value.map { |child| canonical(child) }
        else value
        end
      end
    end
  end
end
