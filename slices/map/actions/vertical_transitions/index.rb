# frozen_string_literal: true

module Map
  module Actions
    module VerticalTransitions
      class Index < Map::Action
        include Deps[repo: "repos.vertical_transition_repo"]

        def handle(request, response)
          transitions = repo.all_transitions
          render_json(response, transitions)
        end
      end
    end
  end
end
