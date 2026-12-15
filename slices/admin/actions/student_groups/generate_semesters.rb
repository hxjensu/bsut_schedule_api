# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class GenerateSemesters < Admin::Action
        # See AddSemester — same GLOBAL-default lockout bug from `action: :write`,
        # same NESTED_PARENT_KEY fix for group_id resolution.
        authorize_as resource: "student_group_semesters", action: :create

        include Deps[
          group_repo:  "repos.student_group_repo",
          provisioner: "student_groups.provision_study_period",
          validation_contract: "contracts.faculties.faculty_id_contract"
        ]

        def handle(request, response)
          params = { faculty_id: request.params[:id] }
          return unless validate_or_render(validation_contract, params, response)

          group = group_repo.find_with_faculty(request.params[:id])
                            .find { |g| g.id == request.params[:id].to_i }

          unless group
            response.status = 404
            response.body = { errors: [{ detail: "StudentGroup not found" }] }.to_json
            return
          end

          result = provisioner.call(
            group_id:          group.id,
            speciality_id:     group.speciality_id,
            year_of_admission: group.year_of_admission,
            students_now:      request.params[:students_now] || 1,
            semester_duration: request.params[:semester_duration] || 18
          )

          if result.success?
            response.status = 200
            response.body = { data: { provisioned: result.value!.size } }.to_json
          else
            response.status = 422
            response.body = { errors: [{ detail: result.failure.last }] }.to_json
          end
        end
      end
    end
  end
end
