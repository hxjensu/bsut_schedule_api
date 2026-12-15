# frozen_string_literal: true

module Portal
  module Actions
    module Kafedras
      class Teachers < Portal::Action
        include Deps[
          repo:                "repos.teacher_repo",
          validation_contract: "contracts.kafedras.teachers_contract",
          serializer:          "serializers.teachers.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teachers = repo.by_kafedra(request.params[:kafedra_id])
          render_serialized(response, serializer, teachers)
        end
      end
    end
  end
end
