# frozen_string_literal: true

module Admin
  module Actions
    module EventTeachers
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.event_teacher_repo",
          event_repo: "repos.schedule_event_repo",
          validation_contract: "contracts.event_teachers.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rec = event_repo.with_placement_lock { repo.delete(request.params[:id]) }

          unless rec
            response.status = 404
            response.body = { error: "Event for teacher not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = rec.to_h

          response.status = 204
        end
      end
    end
  end
end
