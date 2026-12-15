# frozen_string_literal: true

module Admin
  module Actions
    module EventTeachers
      class Create < Admin::Action
        include Deps[
          repo: "repos.event_teacher_repo",
          event_repo: "repos.schedule_event_repo",
          validation_contract: "contracts.event_teachers.create_contract",
          presenter: "presenters.event_teacher_presenter"
        ]

        def handle(request, response)
          event_id = request.params.dig(:event_teacher, :event_id)
          if event_id && repo.count_for_event(event_id) >= APIGeteway::EventLimits::MAX_TEACHERS
            return render_json(response, {
              errors: { base: ["event already has the maximum of #{APIGeteway::EventLimits::MAX_TEACHERS} teachers"] }
            }, status: 422)
          end

          event_repo.with_placement_lock { create_resource(request, response, :event_teacher) }
        end
      end
    end
  end
end
