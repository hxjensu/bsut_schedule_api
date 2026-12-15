# frozen_string_literal: true

module Admin
  module Actions
    module TeacherTimeConstraints
      class Create < Admin::Action
        include Deps[
          repo:                "repos.teacher_time_constraint_repo",
          validation_contract: "contracts.teacher_time_constraints.create_contract",
          presenter:           "presenters.teacher_time_constraint_presenter"
        ]

        def handle(request, response)
          ok, result = validate_with(validation_contract, request.params.to_h)
          return render_json(response, { errors: result }, status: 422) unless ok

          attributes = result[:teacher_time_constraint]
          if repo.find_cell(attributes)
            return render_json(response, { error: "constraint already exists" }, status: 409)
          end

          record = repo.create(attributes)
          present(request, response, presenter, record, status: 201)
        rescue Sequel::UniqueConstraintViolation
          render_json(response, { error: "constraint already exists" }, status: 409)
        end
      end
    end
  end
end
