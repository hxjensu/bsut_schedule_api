# frozen_string_literal: true

module Map
  module Actions
    module FloorEdgeCollections
      class Index < Map::Action
        include Deps[repo: "repos.floor_edge_collection_repo"]

        def handle(request, response)
          floor_edge_collections = repo.all_floor_edge_collections
          render_json(response, floor_edge_collections)
        end
      end
    end
  end
end
