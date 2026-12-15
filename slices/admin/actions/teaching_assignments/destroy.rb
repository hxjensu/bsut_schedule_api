# frozen_string_literal: true

module Admin
  module Actions
    module TeachingAssignments
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.teaching_assignment_repo",
          validation_contract: "contracts.teaching_assignments.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          record = repo.delete(request.params[:id])

          unless record
            response.status = 404
            response.body = { error: "Teaching assignment not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = record.to_h

          response.status = 204
        end
      end
    end
  end
end
