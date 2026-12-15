# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.student_group_repo",
          validation_contract: "contracts.student_groups.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          if repo.has_dependencies?(request.params[:id])
            response.status = 409
            response.body = { error: "Student group has dependent records" }.to_json
            return
          end

          student_group = repo.delete(request.params[:id])

          unless student_group
            response.status = 404
            response.body = { error: "Student group not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = student_group.to_h

          response.status = 204
        rescue Sequel::ForeignKeyConstraintViolation
          response.status = 409
          response.body = { error: "Student group has dependent records" }.to_json
        end
      end
    end
  end
end
