# frozen_string_literal: true

module Admin
  module Actions
    module StudyingGroups
      class Index < Admin::Action
        include Deps[
          repo: "repos.student_group_repo",
          serializer: "serializers.studying_groups.by_semester",
          validation_contract: "contracts.studying_groups.index_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          groups = repo.studying_groups_for_semester(semester_id: request.params[:semester_id])
          render_serialized(response, serializer, groups)
        end
      end
    end
  end
end
