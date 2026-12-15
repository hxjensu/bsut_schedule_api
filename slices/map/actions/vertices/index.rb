# frozen_string_literal: true

module Map
  module Actions
    module Vertices
      class Index < Map::Action
        include Deps[repo: "repos.vertex_repo"]

        def handle(request, response)
          vertices = repo.all_vertices
          render_json(response, vertices)
        end
      end
    end
  end
end
