# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class Index < Admin::Action
        include Deps[
          repo: "repos.student_group_repo",
          validation_contract: "contracts.student_groups.index_contract",
          presenter: "presenters.student_group_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          student_groups = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i,
            faculty_id: request.params[:faculty_id], admission_date: request.params[:admission_date],
            query: request.params[:q]
          )
          present(request, response, presenter, student_groups)
        end
      end
    end
  end
end
