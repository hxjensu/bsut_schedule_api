# frozen_string_literal: true

module Admin
  module Actions
    module WeekdayTransfers
      class Index < Admin::Action
        include Deps[
          repo:                "repos.weekday_transfer_repo",
          validation_contract: "contracts.weekday_transfers.index_contract",
          presenter:           "presenters.weekday_transfer_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          transfers = repo.all_recent(
            page:     (request.params[:page] || 1).to_i,
            per_page: (request.params[:per_page] || 50).to_i
          )
          present(request, response, presenter, transfers)
        end
      end
    end
  end
end
