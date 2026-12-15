# frozen_string_literal: true

module Admin
  module Actions
    module AssignmentRoomReferences
      class Index < Admin::Action
        include Deps[
          repo: "repos.assignment_room_reference_repo",
          validation_contract: "contracts.assignment_room_references.index_contract",
          presenter: "presenters.assignment_room_reference_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          list = repo.all_recent(
            page: (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 20).to_i
          )
          present(request, response, presenter, list)
        end
      end
    end
  end
end
