# frozen_string_literal: true

module Map
  module Actions
    module VirtualLayers
      class Index < Map::Action
        include Deps[repo: "repos.virtual_layer_repo"]

        def handle(request, response)
          layers = repo.all_layers
          render_json(response, layers)
        end
      end
    end
  end
end
