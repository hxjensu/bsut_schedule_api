# frozen_string_literal: true

module Admin
  module Actions
    module Teachers
      class Create < Admin::Action
        include Deps[
          repo:                "repos.teacher_repo",
          tok_repo:            "repos.teacher_on_kafedra_repo",
          validation_contract: "contracts.teachers.create_contract",
          presenter:           "presenters.teacher_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          assignments = request.params[:kafedra_assignments] || []

          teacher = repo.transaction do
            created = repo.create(repo.writable(request.params[:teacher]))
            assignments.each do |assignment|
              tok_repo.create(teacher_id: created.id, **assignment.slice(:kafedra_id, :pochasovoy).compact)
            end
            repo.fetch(created.id)
          end

          present(request, response, presenter, teacher, status: 201)
        end
      end
    end
  end
end
