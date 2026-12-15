# frozen_string_literal: true

module Map
  module Actions
    module MapRooms
      class Search < Map::Action
        include Deps[repo: "repos.map_room_repo"]

        def handle(request, response)
          query = request.params[:query]
          rooms = repo.search_by_query(query)
          render_json(response, rooms)
        end
      end
    end
  end
end
