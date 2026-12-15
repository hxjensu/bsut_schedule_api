# frozen_string_literal: true

module Map
  module Actions
    module MapBuildings
      class Index < Map::Action
        include Deps[repo: "repos.map_buildings_repo"]

        def handle(request, response)
          buildings = repo.all_buildings
          render_json(response, buildings)
        end
      end
    end
  end
end
