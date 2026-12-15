# frozen_string_literal: true

module Map
  module Actions
    module MapRoomGraphLinks
      class Index < Map::Action
        include Deps[repo: "repos.map_room_graph_link_repo"]

        def handle(request, response)
          links = repo.all_links
          render_json(response, links)
        end
      end
    end
  end
end
