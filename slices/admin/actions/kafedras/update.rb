# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      class Update < Admin::Action
        include Deps[
          repo: "repos.kafedra_repo",
          validation_contract: "contracts.kafedras.update_contract",
          presenter: "presenters.kafedra_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :kafedra)
        end
      end
    end
  end
end
