# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      # GET /admin/student_groups/:id/semesters
      #
      # Returns all student_group_semesters for this group, each with its semester,
      # speciality, and faculty nested. Useful for navigating the group's academic timeline.
      # Read-only endpoint — open to any authenticated admin.
      class Semesters < Admin::Action
        authorize_as resource: "student_groups", action: :read

        include Deps[
          repo:                "repos.student_group_semester_repo",
          serializer:          "serializers.student_group_semesters.index",
          validation_contract: "contracts.student_groups.semesters_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          semesters = repo.find_by_group(request.params[:id].to_i)

          render_serialized(response, serializer, semesters)
        end
      end
    end
  end
end
