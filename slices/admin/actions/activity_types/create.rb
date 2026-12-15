# frozen_string_literal: true

module Admin
  module Actions
    module ActivityTypes
      class Create < Admin::Action
        include Deps[repo: "repos.activity_type_repo", validation_contract: "contracts.activity_types.create_contract", presenter: "presenters.activity_type_presenter"]

        def handle(request, response)
          create_resource(request, response, :activity_type)
        end
      end
    end
  end
end
