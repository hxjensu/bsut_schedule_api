# frozen_string_literal: true

module Portal
  module Actions
    module Rooms
      class Index < Portal::Action
        include Deps[
          repo:                "repos.room_repo",
          validation_contract: "contracts.rooms.index_contract",
          serializer:          "serializers.rooms.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          page     = (request.params[:page] || 1).to_i
          per_page = (request.params[:per_page] || 20).to_i
          query    = request.params[:q].to_s.strip

          rooms = if query.empty?
                    repo.all_recent(page: page, per_page: per_page)
                  else
                    repo.search(query, page: page, per_page: per_page)
                  end

          render_serialized(response, serializer, rooms)
        end
      end
    end
  end
end
