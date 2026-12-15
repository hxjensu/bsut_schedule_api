# frozen_string_literal: true

module Map
  module Actions
    module MapRooms
      class Index < Map::Action
        include Deps[repo: "repos.map_room_repo"]

        def handle(request, response)
          rooms = repo.all_rooms
          render_json(response, rooms)
        end
      end
    end
  end
end
