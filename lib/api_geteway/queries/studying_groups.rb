# frozen_string_literal: true

module APIGeteway
  module Queries
    StudyingGroupResult = Struct.new(
      :id, :year_of_admission, :funding_basis, :speciality_id, :speciality_name, :faculty_id,
      :duration_of_study, :students_now, :group_semester_id, :course,
      keyword_init: true
    )

    # Slice-agnostic PORO that queries studying groups for a faculty in a semester.
    #
    # Receives a ROM relation (student_groups) as a constructor argument so that
    # each slice can inject its own slice-local relation — ROM relations are
    # scoped to the slice container and cannot be resolved globally.
    class StudyingGroups
      def initialize(student_groups)
        @student_groups = student_groups
      end

      # Returns studying groups for a faculty in a given semester.
      # Filters to groups whose computed course falls within the speciality's duration.
      #
      # `group_semester_ids`, when given, additionally restricts to that set of
      # student_group_semesters.id — used by callers (e.g. the public portal) that must
      # only surface groups actually present in the schedule; admin callers omit it to see
      # every studying group regardless of schedule state.
      def for_faculty(faculty_id:, semester_id:, group_semester_ids: nil)
        for_semester(semester_id:, faculty_id:, group_semester_ids:)
      end

      # All in-course student-group semesters for a semester, including groups
      # that do not yet have any schedule events. Optional scope filters are used
      # by the administrator's aggregate weekly timetable.
      def for_semester(semester_id:, faculty_id: nil, kafedra_id: nil, group_semester_ids: nil)
        scope = student_groups.dataset.naked
          .join(Sequel[:specialities].as(:sp), Sequel[:sp][:id] => Sequel[:student_groups][:speciality_id])
          .join(Sequel[:student_group_semesters].as(:sgs), Sequel[:sgs][:group_id] => Sequel[:student_groups][:id])
          .join(Sequel[:semesters].as(:sem), Sequel[:sem][:id] => Sequel[:sgs][:semester_id])
          .where(Sequel[:sgs][:semester_id] => semester_id.to_i)
          .where(Sequel.lit(
            "(sem.start_year - EXTRACT(year FROM student_groups.year_of_admission)::int + 1) " \
            "BETWEEN 1 AND sp.duration_of_study"
          ))
        scope = scope.where(Sequel[:sp][:faculty_id] => faculty_id.to_i) if faculty_id
        if kafedra_id
          scope = scope.join(Sequel[:curriculum_streams].as(:cs),
                             Sequel[:cs][:group_semester_id] => Sequel[:sgs][:id])
            .where(Sequel[:cs][:kafedra_id] => kafedra_id.to_i)
        end
        scope = scope.where(Sequel[:sgs][:id] => group_semester_ids) if group_semester_ids

        raw = scope
          .select(
            Sequel[:student_groups][:id],
            Sequel[:student_groups][:year_of_admission],
            Sequel[:student_groups][:funding_basis],
            Sequel[:student_groups][:speciality_id],
            Sequel[:sp][:faculty_id],
            Sequel[:sp][:name].as(:speciality_name),
            Sequel[:sp][:duration_of_study],
            Sequel[:sgs][:students_now],
            Sequel[:sgs][:id].as(:group_semester_id),
            Sequel.lit(
              "(sem.start_year - EXTRACT(year FROM student_groups.year_of_admission)::int + 1)::int"
            ).as(:course)
          )
          .order(Sequel.lit("course"), Sequel[:sp][:name])
          .distinct
          .all

        raw.map { |row| StudyingGroupResult.new(**row) }
      end

      private

      attr_reader :student_groups
    end
  end
end
