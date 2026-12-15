# frozen_string_literal: true

module Admin
  module Actions
    module TeacherTimeConstraints
      class Index < Admin::Action
        include Deps[
          repo: "repos.teacher_time_constraint_repo",
          serializer: "serializers.teacher_time_constraints.index",
          validation_contract: "contracts.teacher_time_constraints.index_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rows = repo.for_teacher_and_semester(
            teacher_id: request.params[:teacher_id],
            semester_id: request.params[:semester_id]
          )
          render_serialized(response, serializer, rows)
        end
      end
    end
  end
end
