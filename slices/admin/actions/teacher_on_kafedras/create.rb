# frozen_string_literal: true

module Admin
  module Actions
    module TeacherOnKafedras
      class Create < Admin::Action
        include Deps[
          repo: "repos.teacher_on_kafedra_repo",
          validation_contract: "contracts.teacher_on_kafedras.create_contract",
          presenter: "presenters.teacher_on_kafedra_presenter"
        ]

        def handle(request, response)
          ok, result = validate_with(validation_contract, request.params.to_h)
          return render_json(response, { errors: result }, status: 422) unless ok

          attributes = result[:teacher_on_kafedra]
          if repo.find_membership(teacher_id: attributes[:teacher_id], kafedra_id: attributes[:kafedra_id])
            return render_json(response, { error: "membership already exists" }, status: 409)
          end

          record = repo.create(attributes)
          present(request, response, presenter, record, status: 201)
        rescue Sequel::UniqueConstraintViolation
          render_json(response, { error: "membership already exists" }, status: 409)
        end
      end
    end
  end
end
