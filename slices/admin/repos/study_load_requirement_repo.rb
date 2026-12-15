# frozen_string_literal: true

module Admin
  module Repos
    # Value object returned by delete_with_snapshot. Contains the fully-hydrated
    # requirement (for display) plus the IDs of every row that cascaded away so
    # the UI can show a confirmation summary.
    DeleteSnapshot = Struct.new(
      :requirement,
      :cascaded_assignment_ids,
      :cascaded_room_reference_ids,
      :cascaded_event_ids,
      :cascaded_event_teacher_ids,
      keyword_init: true
    )

    class StudyLoadRequirementRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      # Legacy method — kept for backward compatibility.
      # For new load-view endpoints use by_group_semester instead.
      def by_group(group_semester_id:)
        base_requirements =
          study_load_requirements
            .join(:curriculum_streams, id: :stream_id)
            .where(Sequel[:curriculum_streams][:group_semester_id] => group_semester_id)
            .combine(:activity_type)
            .to_a

        base_requirements.map do |requirement|
          stream_id   = requirement.stream_id
          stream_row  = curriculum_streams.by_pk(stream_id).one

          linked_groups =
            study_load_requirements.dataset.naked
              .join(:curriculum_streams, id: :stream_id)
              .where(
                Sequel[:curriculum_streams][:kafedra_id] => stream_row&.kafedra_id,
                Sequel[:curriculum_streams][:subject_id] => stream_row&.subject_id,
                Sequel[:study_load_requirements][:activity_type_id] => requirement.activity_type_id,
                Sequel[:study_load_requirements][:hours_per_event]  => requirement.hours_per_event
              )
              .exclude(Sequel[:curriculum_streams][:group_semester_id] => group_semester_id)
              .select(Sequel[:curriculum_streams][:group_semester_id].as(:linked_group_id))
              .all
              .map { |r| r[:linked_group_id] }

          requirement.to_h.merge(linked_group_ids: linked_groups)
        end
      end

      # Requirements for a single group-semester with full nested data for serialization.
      # Used by GET /admin/student_group_semesters/:id/load
      def by_group_semester(group_semester_id:)
        ids = study_load_requirements.dataset.naked
          .join(:curriculum_streams, { id: Sequel[:study_load_requirements][:stream_id] })
          .where(Sequel[:curriculum_streams][:group_semester_id] => group_semester_id.to_i)
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Resolves a subject to the curriculum stream owned by the same
      # group-semester and kafedra as an existing requirement. The caller can
      # then update only the requirement's stream_id while keeping the lookup
      # and authorization decision inside the API boundary.
      def stream_for_subject(requirement_id:, subject_id:)
        source = study_load_requirements.dataset.naked
          .join(:curriculum_streams, { id: Sequel[:study_load_requirements][:stream_id] }, table_alias: :source_stream)
          .where(Sequel[:study_load_requirements][:id] => requirement_id.to_i)
          .select(
            Sequel[:source_stream][:group_semester_id].as(:group_semester_id),
            Sequel[:source_stream][:kafedra_id].as(:kafedra_id)
          ).first
        return nil unless source

        curriculum_streams.dataset.naked
          .where(
            group_semester_id: source[:group_semester_id],
            kafedra_id: source[:kafedra_id],
            subject_id: subject_id.to_i
          ).first
      end

      # Requirements for all streams under a faculty in a specific semester.
      # Used by GET /admin/faculties/:faculty_id/load?semester_id=
      def by_faculty(faculty_id:, semester_id:)
        ids = study_load_requirements.dataset.naked
          .join(:curriculum_streams,      { id: Sequel[:study_load_requirements][:stream_id] })
          .join(:student_group_semesters, { id: Sequel[:curriculum_streams][:group_semester_id] })
          .join(:student_groups,          { id: Sequel[:student_group_semesters][:group_id] }, table_alias: :sg)
          .join(:specialities,            { id: Sequel[:sg][:speciality_id] }, table_alias: :sp)
          .where(
            Sequel[:sp][:faculty_id] => faculty_id.to_i,
            Sequel[:student_group_semesters][:semester_id] => semester_id.to_i
          )
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Requirements for all streams in a semester (semester-wide overview).
      # Used by GET /admin/schedule/load?semester_id=
      def by_semester(semester_id:)
        ids = study_load_requirements.dataset.naked
          .join(:curriculum_streams,      { id: Sequel[:study_load_requirements][:stream_id] })
          .join(:student_group_semesters, { id: Sequel[:curriculum_streams][:group_semester_id] })
          .where(Sequel[:student_group_semesters][:semester_id] => semester_id.to_i)
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Requirements assigned to a specific teacher in a semester.
      # Join path: study_load_requirements ←has_many teaching_assignments →belongs_to teacher_on_kafedras
      # Used by GET /admin/teachers/:teacher_id/load?semester_id=
      def by_teacher(teacher_id:, semester_id:)
        ids = study_load_requirements.dataset.naked
          .join(:teaching_assignments,    { load_requirement_id: Sequel[:study_load_requirements][:id] })
          .join(:teacher_on_kafedras,     { id: Sequel[:teaching_assignments][:teacher_on_kafedra_id] })
          .join(:curriculum_streams,      { id: Sequel[:study_load_requirements][:stream_id] })
          .join(:student_group_semesters, { id: Sequel[:curriculum_streams][:group_semester_id] })
          .where(
            Sequel[:teacher_on_kafedras][:teacher_id] => teacher_id.to_i,
            Sequel[:student_group_semesters][:semester_id] => semester_id.to_i
          )
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Batched stream-sibling lookup.
      #
      # A "sibling" is a group-semester that shares the same
      #   (kafedra_id, subject_id, activity_type_id, hours_per_event)
      # in the same semester — the classic поток (stream cohort) for lectures.
      #
      # Returns { requirement_id => [group_semester_id, ...] }.
      # One query per unique match-tuple (not per requirement) — no N+1.
      # Adds semester_id filter that the old by_group#linked_group_ids was missing.
      def stream_siblings_for(requirements:, semester_id:)
        return {} if requirements.empty?

        req_ids = requirements.map { |r| r.id.to_i }
        result  = req_ids.each_with_object({}) { |id, h| h[id] = [] }

        # Step 1: resolve (req_id, kafedra_id, subject_id, activity_type_id, hours_per_event,
        #         own_group_semester_id) for all source requirements in one query.
        source_rows = study_load_requirements.dataset.naked
          .where(Sequel[:study_load_requirements][:id] => req_ids)
          .join(:curriculum_streams, { id: Sequel[:study_load_requirements][:stream_id] }, table_alias: :src_cs)
          .select(
            Sequel[:study_load_requirements][:id].as(:req_id),
            Sequel[:study_load_requirements][:activity_type_id],
            Sequel[:study_load_requirements][:hours_per_event],
            Sequel[:src_cs][:kafedra_id],
            Sequel[:src_cs][:subject_id],
            Sequel[:src_cs][:group_semester_id]
          ).all

        # Step 2: group by unique match-tuple → collect [req_ids] sharing that tuple.
        tuple_groups = source_rows.group_by do |r|
          [r[:kafedra_id], r[:subject_id], r[:activity_type_id], r[:hours_per_event]]
        end

        # Step 3: one sibling query per unique tuple.
        tuple_groups.each do |tuple, src_rows|
          kafedra_id, subject_id, activity_type_id, hours_per_event = tuple
          own_gsids = src_rows.map { |r| r[:group_semester_id] }.uniq

          sibling_gsids = study_load_requirements.dataset.naked
            .join(:curriculum_streams,      { id: Sequel[:study_load_requirements][:stream_id] }, table_alias: :sib_cs)
            .join(:student_group_semesters, { id: Sequel[:sib_cs][:group_semester_id] }, table_alias: :sib_sgs)
            .where(
              Sequel[:sib_cs][:kafedra_id]                          => kafedra_id,
              Sequel[:sib_cs][:subject_id]                          => subject_id,
              Sequel[:study_load_requirements][:activity_type_id]   => activity_type_id,
              Sequel[:study_load_requirements][:hours_per_event]    => hours_per_event,
              Sequel[:sib_sgs][:semester_id]                        => semester_id.to_i
            )
            .exclude(Sequel[:sib_cs][:group_semester_id] => own_gsids)
            .select(Sequel[:sib_cs][:group_semester_id].as(:gsid))
            .all.map { |r| r[:gsid] }
            .uniq

          src_rows.each { |r| result[r[:req_id]] = sibling_gsids }
        end

        result
      end

      # Deletes a single requirement and returns a pre-deletion snapshot of the row and
      # all child ids that will cascade away (teaching_assignments, assignment_room_references,
      # schedule_events, event_teachers).
      #
      # Returns nil when the requirement does not exist.
      #
      # The snapshot is taken BEFORE deletion so it captures the full hydrated graph.
      # DB ON DELETE CASCADE cleans up all children — only the SLR row itself is deleted here.
      def delete_with_snapshot(id)
        id_i = id.to_i
        transaction do
          # Serialize this delete with FK-backed child creation. PostgreSQL's
          # FOR UPDATE conflicts with the KEY SHARE lock taken by child inserts,
          # so the preview describes the same graph that the cascade removes.
          requirement_row = study_load_requirements.dataset.naked
            .where(id: id_i)
            .for_update
            .first
          next nil if requirement_row.nil?

          requirement = load_with_stream([id_i]).first
          assignment_ids = teaching_assignments.dataset.naked
            .where(load_requirement_id: id_i)
            .select(:id).all.map { |r| r[:id] }

          room_reference_ids = if assignment_ids.empty?
            []
          else
            assignment_room_references.dataset.naked
              .where(teaching_assignment_id: assignment_ids)
              .select(:id).all.map { |r| r[:id] }
          end

          event_ids = schedule_events.dataset.naked
            .where(load_requirement_id: id_i)
            .select(:id).all.map { |r| r[:id] }

          event_teacher_ids = if event_ids.empty?
            []
          else
            event_teachers.dataset.naked
              .where(event_id: event_ids)
              .select(:id).all.map { |r| r[:id] }
          end

          delete(id_i)

          DeleteSnapshot.new(
            requirement:                  requirement,
            cascaded_assignment_ids:      assignment_ids,
            cascaded_room_reference_ids:  room_reference_ids,
            cascaded_event_ids:           event_ids,
            cascaded_event_teacher_ids:   event_teacher_ids
          )
        end
      end

      # Requirements for all streams under a kafedra in a specific semester.
      # Used by GET /admin/kafedras/:kafedra_id/load?semester_id=
      def by_kafedra(kafedra_id:, semester_id:)
        ids = study_load_requirements.dataset.naked
          .join(:curriculum_streams,      { id: Sequel[:study_load_requirements][:stream_id] })
          .join(:student_group_semesters, { id: Sequel[:curriculum_streams][:group_semester_id] })
          .where(
            Sequel[:curriculum_streams][:kafedra_id]          => kafedra_id.to_i,
            Sequel[:student_group_semesters][:semester_id]    => semester_id.to_i
          )
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Load a single requirement by primary key with full stream/group_semester nested data.
      # Used by the recommendation engine to build RequirementContext.
      def by_pk_with_stream(id)
        load_with_stream([id])
      end

      # Finds load_requirements for the sibling group_semesters that share the
      # primary requirement's activity_type, hours_per_event, subject, and kafedra.
      # Returns an Array of requirement ROM objects with stream loaded.
      def sibling_requirements_for(requirement:, sibling_group_semester_ids:)
        return [] if sibling_group_semester_ids.empty?

        stream = requirement.curriculum_stream
        ids = study_load_requirements.dataset.naked
          .join(:curriculum_streams, id: Sequel[:study_load_requirements][:stream_id])
          .where(
            Sequel[:curriculum_streams][:group_semester_id]           => sibling_group_semester_ids,
            Sequel[:curriculum_streams][:subject_id]                  => stream.subject_id,
            Sequel[:curriculum_streams][:kafedra_id]                  => stream.kafedra_id,
            Sequel[:study_load_requirements][:activity_type_id]       => requirement.activity_type_id,
            Sequel[:study_load_requirements][:hours_per_event]        => requirement.hours_per_event
          )
          .select(Sequel[:study_load_requirements][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        load_with_stream(ids)
      end

      # Load a single requirement by primary key with the full stream/group_semester nested data.
      # Used by the SSE LoadBroadcaster to recompute a single row on Redis message.
      def load_one_with_stream(id)
        load_with_stream([id]).first
      end

      private

      # Matches the index serializer graph: include: [:activity_type, curriculum_stream: [:subject, :kafedra]].
      # Used by create_with_associations, update_with_associations, and all_recent.
      def aggregate
        study_load_requirements.combine(
          :activity_type,
          curriculum_stream: [:subject, :kafedra]
        )
      end

      # Load requirements by IDs with the nested data needed for the load-view serializer.
      def load_with_stream(ids)
        study_load_requirements
          .combine(
            :activity_type,
            curriculum_stream: [
              :subject,
              :kafedra,
              student_group_semester: [:semester, student_group: [:speciality]]
            ]
          )
          .where(Sequel[:study_load_requirements][:id] => ids)
          .to_a
      end
    end
  end
end
