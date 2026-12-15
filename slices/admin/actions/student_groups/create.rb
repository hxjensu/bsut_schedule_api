# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class Create < Admin::Action
        include Deps[
          repo: "repos.student_group_repo",
          provisioner: "student_groups.provision_study_period",
          validation_contract: "contracts.student_groups.create_contract",
          presenter: "presenters.student_group_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          # Use bare create so the provisioner can immediately read id and speciality_id
          # from the lightweight struct without paying for association loading.
          student_group = repo.create(repo.writable(request.params[:student_group]))

          auto_provision = request.params[:auto_provision]
          auto_provision = true if auto_provision.nil?

          if auto_provision
            result = provisioner.call(
              group_id:         student_group.id,
              speciality_id:    student_group.speciality_id,
              year_of_admission: student_group.year_of_admission,
              students_now:     request.params[:students_now] || 1,
              semester_duration: request.params[:semester_duration] || 18
            )

            unless result.success?
              response.status = 422
              response.body = { errors: [{ detail: result.failure.last }] }.to_json
              return
            end
          end

          # Hydrate associations for serialization after all mutations are complete.
          present(request, response, presenter, repo.fetch(student_group.id), status: 201)
        end
      end
    end
  end
end
