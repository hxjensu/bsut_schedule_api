# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      # GET /admin/schedule_events/:id/batch
      # Every schedule_events row created together with :id (every group in a
      # shared "поточное" lecture, or just [id] for a lone class) — used by the
      # frontend to show which other groups a delete/edit will also affect.
      class Batch < Admin::Action
        include Deps[
          repo:      "repos.schedule_event_repo",
          presenter: "presenters.schedule_event_presenter"
        ]

        def handle(request, response)
          events = repo.batch_events(request.params[:id].to_i)
          present(request, response, presenter, events)
        end
      end
    end
  end
end
