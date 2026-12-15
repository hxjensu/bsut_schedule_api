# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.schedule_event_repo",
          notify:              "scheduling.notify_schedule_changed",
          validation_contract: "contracts.schedule_events.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id    = request.params[:id].to_i
          batch = request.params[:single].to_s == "1" ? [repo.fetch(id)].compact : repo.batch_events(id)

          if batch.empty?
            response.status = 404
            response.body = { error: "Schedule event not found" }.to_json
            return
          end

          deleted_primary = repo.with_placement_lock do
            batch.each do |event|
              authorizer.authorize!(current_account, resource: "schedule_events", action: :delete, id: event.id)
            end

            batch.each do |event|
              lr_id = event.respond_to?(:load_requirement_id) ? event.load_requirement_id : event[:load_requirement_id]
              repo.delete(event.id)
              next unless lr_id

              semester_id = notify.semester_id_for(lr_id)
              notify.enqueue_for(load_requirement_id: lr_id, semester_id: semester_id, change: :destroyed) if semester_id
            end
            batch.find { |event| event.id == id }
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = deleted_primary.to_h

          response.status = 204
        rescue Admin::Authorization::Forbidden
          log_permission_denied(request, self.class.authorization_descriptor)
          render_json(response, { error: "forbidden" }, status: 403)
        end
      end
    end
  end
end
