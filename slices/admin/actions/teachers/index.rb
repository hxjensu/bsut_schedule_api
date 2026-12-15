# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      class Index < Admin::Action
        include Deps[
          repo: "repos.teacher_repo",
          validation_contract: "contracts.teachers.index_contract",
          presenter: "presenters.teacher_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teachers = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, teachers)
        end
      end
    end
  end
end
