# frozen_string_literal: true

module Admin
  module Actions
    module WeekdayTransfers
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.weekday_transfer_repo",
          event_repo:          "repos.schedule_event_repo",
          validation_contract: "contracts.weekday_transfers.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          deleted = event_repo.with_placement_lock { repo.delete(request.params[:id]) }

          unless deleted
            response.status = 404
            response.body   = { error: "weekday transfer not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = deleted.to_h

          response.status = 204
        end
      end
    end
  end
end
