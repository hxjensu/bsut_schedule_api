# frozen_string_literal: true

require "json"

module Admin
  module Actions
    module TeacherOnKafedras
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.teacher_on_kafedra_repo",
          event_repo: "repos.schedule_event_repo",
          transfers: "relations.event_transfers",
          validation_contract: "contracts.teacher_on_kafedras.destroy_contract",
          teaching_assignments: "relations.teaching_assignments",
          event_teachers: "relations.event_teachers"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          membership_id = request.params[:id].to_i
          rec = nil
          event_repo.with_placement_lock do
            if teaching_assignments.where(teacher_on_kafedra_id: membership_id).exist? ||
                event_teachers.where(teacher_on_kafedra_id: membership_id).exist? ||
                transfers.dataset.where(Sequel.lit("new_teacher_on_kafedra_ids @> ?::jsonb", JSON.generate([membership_id]))).count.positive?
              return render_json(response, { error: "membership is used by teaching assignments or schedule events" }, status: 409)
            end

            rec = repo.delete(membership_id)
          end

          unless rec
            response.status = 404
            response.body = { error: "Teacher on kafedra not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = rec.to_h

          response.status = 204
        rescue Sequel::ForeignKeyConstraintViolation
          render_json(response, { error: "membership is used by teaching assignments or schedule events" }, status: 409)
        end
      end
    end
  end
end
