# frozen_string_literal: true

module Map
  module Actions
    module Edges
      class Index < Map::Action
        include Deps[repo: "repos.edge_repo"]

        def handle(request, response)
          edges = repo.all_edges
          render_json(response, edges)
        end
      end
    end
  end
end
