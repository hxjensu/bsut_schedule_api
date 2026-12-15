# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      class Show < Admin::Action
        include Deps[
          repo: "repos.teacher_repo",
          presenter: "presenters.teacher_presenter",
          validation_contract: "contracts.teachers.show_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teacher = repo.show(request.params[:id].to_i)
          return render_json(response, { error: "Teacher not found" }, status: 404) unless teacher

          present(request, response, presenter, teacher)
        end
      end
    end
  end
end
