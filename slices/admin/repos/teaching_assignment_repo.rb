# frozen_string_literal: true

module Admin
  module Repos
    class TeachingAssignmentRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def show(id)
        aggregate.by_pk(id).one
      end

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      def by_kafedra(kafedra_ids:, semester_id:)
        aggregate
          .join(:teacher_on_kafedras, id: :teacher_on_kafedra_id)
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: :group_semester_id)
          .where(curriculum_streams[:kafedra_id] => kafedra_ids, student_group_semesters[:semester_id] => semester_id)
          .to_a
      end

      def by_teacher(teacher_id:, semester_id:)
        aggregate
          .join(:teacher_on_kafedras, id: :teacher_on_kafedra_id)
          .where(teacher_on_kafedras[:teacher_id] => teacher_id)
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: :group_semester_id)
          .where(student_group_semesters[:semester_id] => semester_id)
          .to_a
      end

      def by_group(group_semester_id:, semester_id:)
        group_requirements = study_load_requirements
          .combine(:curriculum_stream)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: :group_semester_id)
          .where(
            curriculum_streams[:group_semester_id] => group_semester_id,
            student_group_semesters[:semester_id] => semester_id
          )
        requirements_list = group_requirements.to_a
        kafedra_ids = requirements_list.map { |r| r[:curriculum_stream][:kafedra_id] }
        subject_ids = requirements_list.map { |r| r[:curriculum_stream][:subject_id] }
        aggregate
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: :group_semester_id)
          .where(study_load_requirements[:activity_type_id] => group_requirements.pluck(:activity_type_id))
          .where(curriculum_streams[:kafedra_id] => kafedra_ids, student_group_semesters[:semester_id] => semester_id)
          .where(curriculum_streams[:subject_id] => subject_ids).to_a
      end

      def by_faculty(faculty_ids:, semester_id:)
        aggregate
          .join(:study_load_requirements, id: :load_requirement_id)
          .join(:curriculum_streams, id: :stream_id)
          .join(:student_group_semesters, id: :group_semester_id)
          .join(:student_groups, id: :group_id)
          .join(:specialities, id: :speciality_id)
          .where(
            specialities[:faculty_id] => faculty_ids,
            student_group_semesters[:semester_id] => semester_id
          )
          .to_a
      end

      # Batch fetch assignments for a set of load requirement ids.
      # Returns { load_requirement_id => [TeachingAssignment, ...] } with teacher nested.
      # Used by the load composition service — one query, no N+1.
      def for_requirements(requirement_ids:)
        return {} if requirement_ids.empty?

        ids_i = requirement_ids.map(&:to_i)

        teaching_assignments
          .combine(teacher_on_kafedra: [:teacher, :kafedra])
          .where(load_requirement_id: ids_i)
          .to_a
          .group_by(&:load_requirement_id)
      end

      # Replaces the complete set of workload defaults in one transaction. Keeping
      # existing assignment rows where possible avoids needless identifier churn;
      # removed assignment room references are deleted by the database cascade.
      def replace_for_requirement(load_requirement_id:, teacher_on_kafedra_ids:, room_ids:)
        requirement_id = load_requirement_id.to_i
        teacher_ids = teacher_on_kafedra_ids.map(&:to_i).uniq
        selected_room_ids = room_ids.map(&:to_i).uniq

        transaction do
          locked = study_load_requirements.dataset.where(id: requirement_id).for_update.first
          return nil unless locked

          existing = teaching_assignments.dataset.naked.where(load_requirement_id: requirement_id).all
          retained = existing.select { |row| teacher_ids.include?(row[:teacher_on_kafedra_id].to_i) }
          removed_ids = existing.reject { |row| teacher_ids.include?(row[:teacher_on_kafedra_id].to_i) }.map { |row| row[:id] }
          teaching_assignments.where(id: removed_ids).delete if removed_ids.any?

          retained_teacher_ids = retained.map { |row| row[:teacher_on_kafedra_id].to_i }
          created = (teacher_ids - retained_teacher_ids).map do |teacher_id|
            create(load_requirement_id: requirement_id, teacher_on_kafedra_id: teacher_id)
          end
          assignment_ids = retained.map { |row| row[:id].to_i } + created.map { |row| row.id.to_i }

          assignment_room_references.where(teaching_assignment_id: assignment_ids).delete if assignment_ids.any?
          if selected_room_ids.any?
            primary_assignment_id = assignment_ids.first
            raise ArgumentError, "rooms require at least one teacher assignment" unless primary_assignment_id

            selected_room_ids.each_with_index do |room_id, index|
              assignment_room_references.command(:create).call(
                teaching_assignment_id: primary_assignment_id,
                room_id: room_id,
                priority_level: index + 1
              )
            end
          end

          assignment_ids
        end
      end

      private

      def aggregate
        teaching_assignments.combine(
          teacher_on_kafedra: [:teacher, :kafedra],
          load_requirement: [:activity_type, curriculum_stream: [:student_group_semester, :kafedra, :subject]]
        )
      end
    end
  end
end
