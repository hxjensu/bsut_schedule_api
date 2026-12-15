# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      # GET /admin/faculties/:faculty_id/specialities
      #
      # Returns all specialities belonging to this faculty, each with its faculty nested.
      # Supports the org-tree drill-down: faculty → specialities → student_groups.
      # Read-only endpoint — open to any authenticated admin.
      class Specialities < Admin::Action
        authorize_as resource: "faculties", action: :read

        include Deps[
          repo:                "repos.speciality_repo",
          serializer:          "serializers.specialities.index",
          validation_contract: "contracts.faculties.specialities_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          specialities = repo.by_faculty(request.params[:faculty_id].to_i)

          render_serialized(response, serializer, specialities)
        end
      end
    end
  end
end
