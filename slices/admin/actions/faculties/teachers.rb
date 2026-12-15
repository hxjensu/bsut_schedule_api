# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      class Teachers < Admin::Action
        include Deps[
          repo: "repos.teacher_repo",
          serializer: "serializers.teachers.index",
          validation_contract: "contracts.faculties.faculty_id_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teachers = repo.by_faculty(request.params[:faculty_id])
          render_serialized(response, serializer, teachers)
        end
      end
    end
  end
end
