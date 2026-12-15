# frozen_string_literal: true

module Admin
  module StudentGroups
    class ProvisionStudyPeriod < Admin::Operation
      include Deps[
        speciality_repo:   "repos.speciality_repo",
        semester_repo:     "repos.semester_repo",
        group_semester_repo: "repos.student_group_semester_repo"
      ]
      include Dry::Monads[:result]

      DEFAULT_DURATION   = 18
      DEFAULT_STUDENTS   = 1

      def call(group_id:, speciality_id:, year_of_admission:,
               students_now: DEFAULT_STUDENTS, semester_duration: DEFAULT_DURATION)
        speciality = speciality_repo.find_by_id(speciality_id)
        throw_failure(Failure([:speciality_not_found, "Speciality #{speciality_id} not found"])) unless speciality

        admission_year = year_for(year_of_admission)
        duration = speciality.duration_of_study.to_i

        records = group_semester_repo.transaction do
          duration.times.flat_map do |i|
            start_year = admission_year + i
            end_year   = start_year + 1

            [1, 2].map do |number|
              sem = semester_repo.find_or_create(
                start_year: start_year,
                end_year:   end_year,
                number:     number
              )
              group_semester_repo.find_or_create_for_group(
                group_id:     group_id,
                semester_id:  sem.id,
                students_now: students_now.to_i,
                duration:     semester_duration.to_i
              )
            end
          end
        end

        records
      rescue StandardError => e
        Hanami.app["logger"].error("ProvisionStudyPeriod failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:provision_failed, "request could not be processed"]))
      end

      private

      def year_for(value)
        case value
        when Date   then value.year
        when String then Date.parse(value).year
        else             value.to_i
        end
      end
    end
  end
end
