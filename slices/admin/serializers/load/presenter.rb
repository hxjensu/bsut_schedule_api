# frozen_string_literal: true

module Admin
  module Serializers
    module Load
      # Shared projection helpers for plain (non-JSON:API) load-distribution serializers.
      #
      # Used by:
      #   - Serializers::Load::Entry         (GET /schedule/load)
      #   - Serializers::Scheduling::SlotRecommendations (POST /schedule_recommendations)
      #   - Scheduling::Sse::LoadBroadcaster (GET /schedule/load/stream, SSE)
      #
      # Callers assemble the top-level entry hash themselves (so they control the id key
      # name, computed fields, and any endpoint-specific additions); this module supplies
      # the reusable sub-projections.
      module Presenter
        module_function

        # Scalar requirement fields shared across all three endpoints.
        # Does NOT include :id — the caller chooses the key name (e.g. :id vs :load_requirement_id).
        def requirement_attrs(req)
          {
            hours_per_event:            req.hours_per_event,
            hours_assigned:             req.hours_assigned,
            requires_consecutive_pairs: req.requires_consecutive_pairs,
            split_strategy:             req.split_strategy
          }
        end

        def activity_type(at)
          return nil unless at
          { id: at.id, name: at.name, short_name: at.short_name }
        end

        def subject(s)
          return nil unless s
          { id: s.id, name: s.name, short_name: s.short_name }
        end

        def kafedra(k)
          return nil unless k
          { id: k.id, name: k.name, short_name: k.short_name }
        end

        def group_semester(gs)
          return nil unless gs

          semester_data = if gs.attributes.key?(:semester) && gs.semester
            {
              id:         gs.semester.id,
              number:     gs.semester.number,
              start_year: gs.semester.start_year,
              end_year:   gs.semester.end_year
            }
          end

          student_group_data = if gs.attributes.key?(:student_group) && gs.student_group
            speciality_data = if gs.student_group.attributes.key?(:speciality) && gs.student_group.speciality
              { id: gs.student_group.speciality.id, name: gs.student_group.speciality.name }
            end
            {
              id:                gs.student_group.id,
              year_of_admission: gs.student_group.year_of_admission,
              funding_basis: gs.student_group.funding_basis,
              speciality:        speciality_data
            }
          end

          {
            id:            gs.id,
            semester_id:   gs.semester_id,
            students_now:  gs.students_now,
            course_number: gs.course_number,
            semester:      semester_data,
            student_group: student_group_data
          }
        end

        # Full curriculum_stream node — used by the REST overview and recommendations.
        def stream(s)
          return nil unless s

          {
            id:                     s.id,
            course:                 s.course,
            group_semester_id:      s.group_semester_id,
            subject:                subject(s.subject),
            kafedra:                kafedra(s.kafedra),
            student_group_semester: group_semester(s.student_group_semester)
          }
        end

        # Lean curriculum_stream reference for the SSE per-update payload.
        # Keeps per-message size small; clients join against the snapshot for richer data.
        def stream_ref(s)
          return nil unless s
          { id: s.id, subject: subject(s.subject) }
        end
      end
    end
  end
end
