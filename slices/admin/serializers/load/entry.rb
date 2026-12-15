# frozen_string_literal: true

module Admin
  module Serializers
    module Load
      # Plain callable serializer (not JSONAPI) for the composite load-view response.
      # Returns a { data: [...] } hash as a JSON string via #call.
      #
      # Each entry corresponds to one study_load_requirement enriched by:
      #   stream        — the curriculum_stream + subject/kafedra/group_semester/course
      #   activity_type — the activity type for this requirement line
      #   teachers      — teaching_assignments with teacher and kafedra nested
      #   stream_siblings — group_semester_ids that share the same поток (cohort)
      #   stream_sibling_groups — the same group_semesters as stream_siblings, hydrated
      #                    (same shape as stream.student_group_semester) for display
      #   reservations  — assignment_room_references with room nested
      #
      # Sub-projections (stream, activity_type, subject, kafedra, group_semester) are
      # delegated to Admin::Serializers::Load::Presenter for consistency with the
      # recommendations and SSE serializers.
      class Entry
        def call(entries)
          { data: entries.map { |e| serialize_entry(e) } }.to_json
        end

        private

        def serialize_entry(entry)
          req = entry.requirement
          {
            id:              req.id,
            **Presenter.requirement_attrs(req),
            activity_type:   Presenter.activity_type(req.activity_type),
            stream:          Presenter.stream(req.curriculum_stream),
            teachers:              entry.teachers.map { |ta| serialize_teacher(ta) },
            stream_siblings:       entry.stream_siblings,
            stream_sibling_groups: entry.stream_sibling_groups.map { |gs| Presenter.group_semester(gs) },
            reservations:          entry.reservations.map { |ref| serialize_reservation(ref) },
            actual_hours:    entry.actual_hours,
            control_sum:     entry.control_sum,
            subgroup_hours:  entry.subgroup_hours,
            week_breakdown:  {
              both: entry.breakdown.fetch("both", 0),
              even: entry.breakdown.fetch("even", 0),
              odd:  entry.breakdown.fetch("odd",  0)
            }
          }
        end

        def serialize_teacher(ta)
          tok     = ta.teacher_on_kafedra
          teacher = tok&.teacher
          kafedra = tok&.kafedra
          {
            teaching_assignment_id: ta.id,
            teacher_on_kafedra_id:  ta.teacher_on_kafedra_id,
            teacher: teacher ? {
              id:          teacher.id,
              last_name:   teacher.last_name,
              first_name:  teacher.first_name,
              middle_name: teacher.middle_name
            } : nil,
            kafedra: kafedra ? { id: kafedra.id, name: kafedra.name } : nil
          }
        end

        def serialize_reservation(ref)
          room = ref.room
          {
            id:                     ref.id,
            teaching_assignment_id: ref.teaching_assignment_id,
            priority_level:         ref.priority_level,
            room:                   room ? { id: room.id, name: room.name } : nil
          }
        end
      end
    end
  end
end
