# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      class Kafedras < Admin::Action
        include Deps[
          repo: "repos.teacher_on_kafedra_repo",
          presenter: "presenters.teacher_on_kafedra_presenter",
          validation_contract: "contracts.teachers.kafedras_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          present(request, response, presenter, repo.by_teacher(request.params[:teacher_id]))
        end
      end
    end
  end
end
