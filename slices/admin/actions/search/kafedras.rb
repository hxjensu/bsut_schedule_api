# frozen_string_literal: true

module Admin
  module Actions
    module Search
      class Kafedras < Admin::Action
        include Deps[
          repo: "repos.kafedra_repo",
          serializer: "serializers.kafedras.index",
          validation_contract: "contracts.search.query_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          results = repo.search(request.params[:q])
          render_serialized(response, serializer, results)
        end
      end
    end
  end
end
