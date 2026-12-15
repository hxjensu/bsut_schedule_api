# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      class Create < Admin::Action
        include Deps[
          repo: "repos.kafedra_repo",
          validation_contract: "contracts.kafedras.create_contract",
          presenter: "presenters.kafedra_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :kafedra)
        end
      end
    end
  end
end
