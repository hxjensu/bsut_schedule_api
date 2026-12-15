# frozen_string_literal: true

module Admin
  module Actions
    module Posts
      class Update < Admin::Action
        include Deps[
          repo: "repos.post_repo",
          validation_contract: "contracts.posts.update_contract",
          presenter: "presenters.post_presenter"
        ]

        def handle(request, response)
          update_resource(request, response, :post)
        end
      end
    end
  end
end
