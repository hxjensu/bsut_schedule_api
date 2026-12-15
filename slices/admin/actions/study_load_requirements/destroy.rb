# frozen_string_literal: true

module Admin
  module Actions
    module StudyLoadRequirements
      # DELETE /admin/study_load_requirements/:id
      #
      # Deletes the requirement and returns a 200 snapshot of everything that cascaded
      # away (teaching_assignments, assignment_room_references, schedule_events,
      # event_teachers). DB ON DELETE CASCADE handles the actual child-row cleanup;
      # this endpoint surfaces those IDs for UI confirmation / audit.
      #
      # Returns 404 when the requirement does not exist.
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.study_load_requirement_repo",
          serializer:          "serializers.study_load_requirements.deleted",
          validation_contract: "contracts.study_load_requirements.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          snapshot = repo.delete_with_snapshot(request.params[:id])

          unless snapshot
            response.status = 404
            response.body = { error: "Study load requirement not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = snapshot.to_h

          render_serialized(response, serializer, snapshot, status: 200)
        end
      end
    end
  end
end
