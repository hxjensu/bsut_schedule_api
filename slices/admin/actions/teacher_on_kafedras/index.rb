# frozen_string_literal: true

module Admin
  module Actions
    module TeacherOnKafedras
      class Index < Admin::Action
        include Deps[
          repo: "repos.teacher_on_kafedra_repo",
          validation_contract: "contracts.teacher_on_kafedras.index_contract",
          presenter: "presenters.teacher_on_kafedra_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          list = if request.params[:kafedra_id]
                   repo.by_kafedra(request.params[:kafedra_id], limit: 100)
                 else
                   repo.all_recent(
                     page: (request.params[:page] || 1).to_i,
                     per_page: (request.params[:per_page] || 20).to_i
                   )
                 end
          present(request, response, presenter, list)
        end
      end
    end
  end
end
