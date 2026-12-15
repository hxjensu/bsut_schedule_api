# frozen_string_literal: true

module Admin
  module Actions
    module EventTeachers
      class Update < Admin::Action
        include Deps[
          repo: "repos.event_teacher_repo",
          event_repo: "repos.schedule_event_repo",
          validation_contract: "contracts.event_teachers.update_contract",
          presenter: "presenters.event_teacher_presenter"
        ]

        def handle(request, response)
          event_repo.with_placement_lock { update_resource(request, response, :event_teacher) }
        end
      end
    end
  end
end
