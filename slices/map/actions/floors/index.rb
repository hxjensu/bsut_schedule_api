# frozen_string_literal: true

module Map
  module Actions
    module Floors
      class Index < Map::Action
        include Deps[repo: "repos.floor_repo"]

        def handle(request, response)
          floors = repo.all_floors
          render_json(response, floors)
        end
      end
    end
  end
end
