# frozen_string_literal: true

module Admin
  module Actions
    module Me
      # GET /admin/me/kafedras
      #
      # Returns the kafedras (departments) this teacher belongs to via the
      # teacher_on_kafedras junction. Resolved live from the DB so membership
      # changes take effect immediately without requiring a new token.
      #
      # The teacher_id comes exclusively from the JWT — no id param accepted.
      class Kafedras < Me::Action
        authorize_as resource: "me_kafedras", action: :read

        include Deps[
          repo:       "repos.teacher_on_kafedra_repo",
          serializer: "serializers.me.kafedras"
        ]

        def handle(_request, response)
          teacher_id = require_teacher_identity!

          memberships = repo.by_teacher(teacher_id)

          render_serialized(response, serializer, memberships)
        end
      end
    end
  end
end
