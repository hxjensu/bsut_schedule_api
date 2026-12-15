# frozen_string_literal: true

module Admin
  module Actions
    module Views
      class TeacherConstraints < Admin::Action
        include Deps[
          repo: "repos.mv_teacher_time_constraints_repo",
          validation_contract: "contracts.views.teacher_semester_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          p = request.params
          rows =
            if p[:teacher_id] && p[:semester_id]
              repo.for_teacher_and_semester(teacher_id: p[:teacher_id], semester_id: p[:semester_id])
            elsif p[:semester_id]
              repo.for_semester(p[:semester_id])
            else
              []
            end

          render_serialized(response, Admin::Serializers::TeacherConstraintsViewSerializer, rows)
        end
      end
    end
  end
end
