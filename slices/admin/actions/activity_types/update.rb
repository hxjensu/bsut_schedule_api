# frozen_string_literal: true

module Admin
  module Actions
    module ActivityTypes
      class Update < Admin::Action
        include Deps[repo: "repos.activity_type_repo", validation_contract: "contracts.activity_types.update_contract", presenter: "presenters.activity_type_presenter"]

        def handle(request, response)
          update_resource(request, response, :activity_type)
        end
      end
    end
  end
end
