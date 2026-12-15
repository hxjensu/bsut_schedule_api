# frozen_string_literal: true

module Admin
  module Actions
    module TeacherTimeConstraints
      class Destroy < Admin::Action
        include Deps[
          repo: "repos.teacher_time_constraint_repo"
        ]

        def handle(request, response)
          deleted = repo.delete(request.params[:id])

          if deleted
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = deleted.to_h
            response.status = 204
          else
            response.status = 404
            response.format = :json
            response.body   = { error: "Teacher time constraint not found" }.to_json
          end
        end
      end
    end
  end
end
