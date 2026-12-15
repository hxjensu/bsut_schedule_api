# frozen_string_literal: true

module Admin
  module Actions
    module AssignmentRoomReferences
      class Create < Admin::Action
        include Deps[
          repo: "repos.assignment_room_reference_repo",
          validation_contract: "contracts.assignment_room_references.create_contract",
          presenter: "presenters.assignment_room_reference_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.create_with_associations(request.params[:assignment_room_reference])

          present(request, response, presenter, record, status: 201)
        end
      end
    end
  end
end
