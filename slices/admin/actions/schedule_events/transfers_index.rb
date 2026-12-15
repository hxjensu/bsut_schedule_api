# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      # GET /admin/schedule_events/:id/transfers
      class TransfersIndex < Admin::Action
        include Deps[
          repo:      "repos.event_transfer_repo",
          presenter: "presenters.event_transfer_presenter"
        ]

        def handle(request, response)
          transfers = repo.for_schedule_event(request.params[:id])
          present(request, response, presenter, transfers)
        end
      end
    end
  end
end
