# frozen_string_literal: true

module Admin
  module Actions
    module Posts
      class Create < Admin::Action
        include Deps[
          repo: "repos.post_repo",
          validation_contract: "contracts.posts.create_contract",
          presenter: "presenters.post_presenter"
        ]

        def handle(request, response)
          create_resource(request, response, :post)
        end
      end
    end
  end
end
