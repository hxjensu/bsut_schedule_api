# frozen_string_literal: true

module Admin
  module Repos
    class CurriculumStreamRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def delete_with_dependency_check(id)
        stream_id = Integer(id)

        transaction do
          stream = curriculum_streams.dataset.where(id: stream_id).for_update.first
          next({ status: :missing }) unless stream

          requirements_count = curriculum_streams.dataset.db[:study_load_requirements]
            .where(stream_id:).count
          next({ status: :blocked, stream:, dependencies: { study_load_requirements: requirements_count } }) if requirements_count.positive?

          deleted = curriculum_streams.dataset.where(id: stream_id).delete
          deleted.positive? ? { status: :deleted, stream: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def by_group(group_semester_id:, course: nil)
        q = aggregate_details.where(group_semester_id: group_semester_id)
        q = q.where(course: course) if course
        q.to_a
      end

      def find_by_id(id)
        curriculum_streams.by_pk(id).one
      end

      # Streams for a specific kafedra in a semester.
      # Used by GET /admin/kafedras/:kafedra_id/curriculum_streams?semester_id=
      def by_kafedra(kafedra_id:, semester_id:, course: nil)
        ids = curriculum_streams.dataset.naked
          .join(:student_group_semesters, id: :group_semester_id)
          .where(
            Sequel[:curriculum_streams][:kafedra_id]       => kafedra_id.to_i,
            Sequel[:student_group_semesters][:semester_id] => semester_id.to_i
          )
          .then { |q| course ? q.where(Sequel[:curriculum_streams][:course] => course.to_i) : q }
          .select(Sequel[:curriculum_streams][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        aggregate_details.where(Sequel[:curriculum_streams][:id] => ids).to_a
      end

      def by_faculty(faculty_id:, semester_id:, course: nil)
        ids = curriculum_streams.dataset.naked
          .join(:student_group_semesters, id: :group_semester_id)
          .join(:student_groups, { id: Sequel[:student_group_semesters][:group_id] }, table_alias: :sg)
          .join(:specialities, { id: Sequel[:sg][:speciality_id] }, table_alias: :sp)
          .where(Sequel[:sp][:faculty_id] => faculty_id.to_i)
          .where(Sequel[:student_group_semesters][:semester_id] => semester_id.to_i)
          .then { |q| course ? q.where(Sequel[:curriculum_streams][:course] => course.to_i) : q }
          .select(Sequel[:curriculum_streams][:id])
          .all.map { |r| r[:id] }

        return [] if ids.empty?

        aggregate_details.where(Sequel[:curriculum_streams][:id] => ids).to_a
      end

      # Deletes the entire load distribution for a group-semester and returns a
      # pre-deletion snapshot of the hydrated streams.
      #
      # The snapshot is taken BEFORE deletion so the serializer has the full graph.
      # DB cascades (study_load_requirements ON DELETE CASCADE, and teaching_assignments/
      # schedule_events further down) clean up all child rows automatically — only the
      # curriculum_streams rows themselves need to be deleted here.
      #
      # Returns [] when no distribution exists (group-semester has no streams).
      def delete_for_group_semester(group_semester_id)
        group_semester_id = Integer(group_semester_id)

        transaction do
          db = curriculum_streams.dataset.db
          group_semester = db[:student_group_semesters]
            .where(id: group_semester_id)
            .for_update
            .first
          next [] unless group_semester

          # Lock the full cascade chain before reading the returned snapshot.
          # This prevents FK-backed writes from adding streams, requirements,
          # assignments, room references or events after the snapshot is taken.
          ids = curriculum_streams.dataset
            .where(group_semester_id:)
            .for_update
            .select(:id)
            .all
            .map { |row| row[:id] }
          next [] if ids.empty?

          requirement_ids = db[:study_load_requirements]
            .where(stream_id: ids)
            .for_update
            .select(:id)
            .all
            .map { |row| row[:id] }
          assignment_ids = if requirement_ids.empty?
            []
          else
            db[:teaching_assignments]
              .where(load_requirement_id: requirement_ids)
              .for_update
              .select(:id)
              .all
              .map { |row| row[:id] }
          end

          unless assignment_ids.empty?
            db[:assignment_room_references]
              .where(teaching_assignment_id: assignment_ids)
              .for_update
              .all
          end
          unless requirement_ids.empty?
            db[:schedule_events]
              .where(load_requirement_id: requirement_ids)
              .for_update
              .all
          end

          snapshot = created_for_load(ids)
          ids.each { |id| delete(id) }
          snapshot
        end
      end

      # Returns fully-hydrated stream aggregates for the load-create serializer.
      # Called by Admin::Load::CreateForGroupSemester after the transaction commits
      # so the response includes subjects, kafedras, and all newly created
      # requirements, teaching assignments, and room references.
      def created_for_load(ids)
        return [] if ids.empty?

        curriculum_streams
          .combine(:subject, :kafedra, study_load_requirements: [
            :activity_type,
            teaching_assignments: [:teacher_on_kafedra, assignment_room_references: [:room]]
          ])
          .where(id: ids)
          .to_a
      end

      private

      # Presenter's combine_graph is the single source of truth for the
      # association graph shared between serializer and DB combine.
      # paths_to_combine is defined in Admin::DB::Repo base class.
      def aggregate
        curriculum_streams.combine(
          *paths_to_combine(Admin::Presenters::CurriculumStreamPresenter.combine_graph)
        )
      end

      # Richer graph for specialized read endpoints (by_kafedra, by_group, by_faculty),
      # matching what Serializers::CurriculumStreams::Index actually renders (deeper than
      # the plain presenter graph: the full teaching_assignments chain), plus the
      # group-semester needed for scoping queries.
      def aggregate_details
        curriculum_streams.combine(
          :student_group_semester,
          *paths_to_combine(Admin::Serializers::CurriculumStreams::Index::INCLUDE_PATHS)
        )
      end
    end
  end
end
