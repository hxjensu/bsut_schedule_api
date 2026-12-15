# frozen_string_literal: true

module Admin
  module Actions
    module Search
      class Rooms < Admin::Action
        include Deps[
          repo: "repos.room_repo",
          serializer: "serializers.rooms.index",
          validation_contract: "contracts.search.query_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          render_serialized(response, serializer, repo.search(request.params[:q]))
        end
      end
    end
  end
end
