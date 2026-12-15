# frozen_string_literal: true

module Admin
  module Actions
    module RoomTypes
      class Create < Admin::Action
        include Deps[
          repo: "repos.room_type_repo",
          validation_contract: "contracts.room_types.create_contract",
          presenter: "presenters.room_type_presenter"
        ]

        def handle(request, response)
          ok, result = validate_with(validation_contract, request.params.to_h)
          return render_json(response, { errors: result }, status: 422) unless ok

          room_type = repo.create_with_associations(result[:room_type])
          present(request, response, presenter, room_type, status: 201)
        end
      end
    end
  end
end
