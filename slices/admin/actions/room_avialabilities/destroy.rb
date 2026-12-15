# frozen_string_literal: true

module Admin
  module Actions
    module RoomAvialabilities
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.room_avialability_repo",
          validation_contract: "contracts.room_avialabilities.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          aviability = repo.delete(request.params[:id])

          unless aviability
            response.status = 404
            response.body = { error: "Room aviability not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = aviability.to_h

          response.status = 204
        end
      end
    end
  end
end
