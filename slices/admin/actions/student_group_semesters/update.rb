# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      class Update < Admin::Action
        include Deps[
          repo: "repos.student_group_semester_repo",
          validation_contract: "contracts.student_group_semesters.update_contract",
          presenter: "presenters.student_group_semester_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.update_with_associations(request.params[:id], request.params[:student_group_semester])

          unless record
            response.status = 404
            response.body = { error: "Student group semester not found" }.to_json
            return
          end

          present(request, response, presenter, record)
        end
      end
    end
  end
end
