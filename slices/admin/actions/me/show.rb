# frozen_string_literal: true

module Admin
  module Actions
    module Me
      # GET /admin/me
      #
      # Returns the authenticated account's own teacher profile.
      # The teacher_id is always taken from the JWT — never from params —
      # so there is no IDOR surface.
      #
      # Response includes:
      #   - account metadata carried in the JWT (role, must_change_password)
      #   - teacher record fields (name, post, degree, title)
      class Show < Me::Action
        authorize_as resource: "me", action: :read

        include Deps[
          teacher_repo: "repos.teacher_repo"
        ]

        def handle(_request, response)
          teacher_id = require_teacher_identity!

          teacher = teacher_repo.fetch(teacher_id)

          unless teacher
            response.status = 404
            response.body   = { error: "teacher record not found" }.to_json
            return
          end

          response.status = 200
          response.body   = {
            data: {
              type: "me",
              id:   current_account.id,
              attributes: {
                role:                current_account.role,
                must_change_password: current_account.must_change_password,
                teacher_id:          teacher.id,
                first_name:          teacher.first_name,
                middle_name:         teacher.middle_name,
                last_name:           teacher.last_name,
                sovmestitel:         teacher.respond_to?(:sovmestitel) ? teacher.sovmestitel : nil
              }
            }
          }.to_json
        end
      end
    end
  end
end
