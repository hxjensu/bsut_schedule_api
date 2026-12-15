# frozen_string_literal: true

module Map
  module Actions
    module Routes
      class RoomToRoom < Map::Action
        include Deps[repo: "repos.map_room_repo"]
        include Map::Actions::Concerns::ContractRunner

        def handle(request, response)
          return unless validate_or_render(Map::Contracts::Routes::RoomToRoomContract.new, request.params.to_h, response)
          geojson = repo.route_for_rooms(request.params[:from], request.params[:to])

          if geojson.nil?
            render_json(response, { error: "One or both rooms are not connected to the routing graph" }, status: 404)
            return
          end

          render_json(response, geojson)
        end
      end
    end
  end
end
