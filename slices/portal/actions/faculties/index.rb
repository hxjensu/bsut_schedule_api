# frozen_string_literal: true

module Portal
  module Actions
    module Faculties
      class Index < Portal::Action
        include Deps[
          repo:                "repos.faculty_repo",
          validation_contract: "contracts.faculties.index_contract",
          serializer:          "serializers.faculties.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          # The contract validates page/per_page but `all` ignored them entirely,
          # silently returning every faculty on every request (security review
          # 2026-07-12 P4).
          page     = (request.params[:page]     || 1).to_i
          per_page = (request.params[:per_page] || 20).to_i

          faculties = repo.all_recent(page: page, per_page: per_page)
          render_serialized(response, serializer, faculties)
        end
      end
    end
  end
end
