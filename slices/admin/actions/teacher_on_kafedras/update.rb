# frozen_string_literal: true

module Admin
  module Actions
    module TeacherOnKafedras
      class Update < Admin::Action
        include Deps[
          repo: "repos.teacher_on_kafedra_repo",
          validation_contract: "contracts.teacher_on_kafedras.update_contract",
          presenter: "presenters.teacher_on_kafedra_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :teacher_on_kafedra)
        rescue Sequel::UniqueConstraintViolation
          render_json(response, { error: "membership already exists" }, status: 409)
        end
      end
    end
  end
end
