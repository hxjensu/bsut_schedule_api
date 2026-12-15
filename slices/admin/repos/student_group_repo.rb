# frozen_string_literal: true

require "api_geteway/queries/studying_groups"

module Admin
  module Repos
    # Backward-compat alias — real struct lives in shared query layer.
    StudyingGroupResult = APIGeteway::Queries::StudyingGroupResult

    class StudentGroupRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def show(id)
        aggregate.by_pk(id).one
      end

      def all_recent(page:, per_page:, faculty_id: nil, admission_date: nil, query: nil)
        ids = student_groups.dataset.naked
          .join(Sequel[:specialities].as(:filter_sp), Sequel[:filter_sp][:id] => Sequel[:student_groups][:speciality_id])
        ids = ids.where(Sequel[:filter_sp][:faculty_id] => faculty_id.to_i) if faculty_id
        ids = ids.where(Sequel[:student_groups][:year_of_admission] => admission_date) if admission_date
        if query && !query.to_s.strip.empty?
          text = query.to_s.strip.gsub(/[\\%_]/) { |char| "\\#{char}" }
          course = "(EXTRACT(year FROM CURRENT_DATE)::int - CASE WHEN EXTRACT(month FROM CURRENT_DATE) < 9 THEN 1 ELSE 0 END " \
            "- EXTRACT(year FROM student_groups.year_of_admission)::int + 1)"
          label = Sequel.lit("filter_sp.name || '-' || " \
            "CASE WHEN #{course} BETWEEN 1 AND filter_sp.duration_of_study THEN #{course}::text ELSE '' END || " \
            "CASE WHEN student_groups.funding_basis = 'paid' THEN '2' ELSE '1' END")
          ids = ids.where(Sequel.|(Sequel.ilike(Sequel[:filter_sp][:name], "%#{text}%"), Sequel.ilike(label, "%#{text}%")))
        end
        ids = ids.select(Sequel[:student_groups][:id])
        student_groups.where(id: ids).combine(speciality: [:faculty]).order(Sequel[:student_groups][:id]).page(page).per_page(per_page).to_a
      end

      def admission_years
        student_groups.dataset.naked.exclude(year_of_admission: nil).unordered
          .select_map(Sequel.lit("DISTINCT EXTRACT(year FROM year_of_admission)::int"))
          .compact.sort.reverse
      end

      def find_with_faculty(id)
        # generate_semesters passes the student_group id; return it as a 1-element array
        # so the action's .find { |g| g.id == id.to_i } locates the group.
        found = aggregate.by_pk(id.to_i).one
        found ? [found] : []
      end

      def find_with_speciality(speciality_id)
        aggregate.where(speciality_id: speciality_id).to_a
      end

      def has_dependencies?(group_id)
        id = Integer(group_id)
        student_group_semesters.where(group_id: id).exist? ||
          weekday_transfers.where(student_group_id: id).exist?
      end

      def studying_groups_for_faculty(faculty_id:, semester_id:)
        studying_groups_query.for_faculty(faculty_id: faculty_id, semester_id: semester_id)
      end

      def studying_groups_for_semester(semester_id:, faculty_id: nil, kafedra_id: nil)
        studying_groups_query.for_semester(semester_id:, faculty_id:, kafedra_id:)
      end

      private

      def studying_groups_query
        @studying_groups_query ||= APIGeteway::Queries::StudyingGroups.new(student_groups)
      end

      # Extended from combine(:speciality) to match serializer include: { speciality: [:faculty] }.
      # This fixes the bug where the faculty nested inside speciality was always nil in responses.
      def aggregate
        student_groups.combine(speciality: [:faculty])
      end
    end
  end
end
