# frozen_string_literal: true

module Admin
  module Actions
    module AssignmentRoomReferences
      class Update < Admin::Action
        include Deps[
          repo: "repos.assignment_room_reference_repo",
          validation_contract: "contracts.assignment_room_references.update_contract",
          presenter: "presenters.assignment_room_reference_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.update_with_associations(request.params[:id], request.params[:assignment_room_reference])

          unless record
            response.status = 404
            response.body = { error: "Assignment room reference not found" }.to_json
            return
          end

          present(request, response, presenter, record)
        end
      end
    end
  end
end
