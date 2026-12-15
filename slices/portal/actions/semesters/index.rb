# frozen_string_literal: true

module Portal
  module Actions
    module Semesters
      class Index < Portal::Action
        include Deps[
          repo:                "repos.semester_repo",
          validation_contract: "contracts.semesters.index_contract",
          serializer:          "serializers.semesters.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          semesters = repo.all_recent(
            page:     (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          render_serialized(response, serializer, semesters)
        end
      end
    end
  end
end
