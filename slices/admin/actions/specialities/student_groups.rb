# frozen_string_literal: true

module Admin
  module Actions
    module Specialities
      # GET /admin/specialities/:speciality_id/student_groups
      #
      # Returns all student_groups enrolled in this speciality, each with its speciality
      # and faculty nested. Supports the org-tree drill-down: speciality → groups.
      # Read-only endpoint — open to any authenticated admin.
      class StudentGroups < Admin::Action
        authorize_as resource: "specialities", action: :read

        include Deps[
          repo:                "repos.student_group_repo",
          serializer:          "serializers.student_groups.index",
          validation_contract: "contracts.specialities.student_groups_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          groups = repo.find_with_speciality(request.params[:speciality_id].to_i)

          render_serialized(response, serializer, groups)
        end
      end
    end
  end
end
