# frozen_string_literal: true

module Admin
  module Actions
    module WeekdayTransfers
      class Create < Admin::Action
        include Deps[
          repo:                "repos.weekday_transfer_repo",
          event_repo:          "repos.schedule_event_repo",
          validation_contract: "contracts.weekday_transfers.create_contract",
          presenter:           "presenters.weekday_transfer_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = repo.writable(request.params[:weekday_transfer]).merge(created_by_id: current_account.id)
          record = event_repo.with_placement_lock { repo.create(attrs) }
          present(request, response, presenter, record, status: 201)
        rescue ROM::SQL::UniqueConstraintError, Sequel::UniqueConstraintViolation
          response.status = 409
          response.body   = { error: "a transfer already exists for that date/scope" }.to_json
        end
      end
    end
  end
end
