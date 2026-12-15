# frozen_string_literal: true

module Admin
  module Actions
    module Me
      class Semesters < Me::Action
        authorize_as resource: "me_semesters", action: :read

        include Deps[
          repo: "repos.semester_repo",
          serializer: "serializers.me.semesters"
        ]

        def handle(_request, response)
          teacher_id = require_teacher_identity!
          render_serialized(response, serializer, repo.for_teacher(teacher_id))
        end
      end
    end
  end
end
