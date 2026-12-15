# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroups
      class AddSemester < Admin::Action
        # Was `action: :write` — not a real WRITE_MATRIX key, so this silently fell
        # through to the GLOBAL/super_admin-only default regardless of the FACULTY tier
        # actually declared for this resource, locking out faculty_admin (security
        # review 2026-07-12 P4). `:group_id` comes from the parent route's `:id`, not
        # the body — see ScopeResolver::NESTED_PARENT_KEY.
        authorize_as resource: "student_group_semesters", action: :create

        include Deps[
          group_semester_repo: "repos.student_group_semester_repo",
          validation_contract: "contracts.student_groups.add_semester_contract",
          serializer: "serializers.student_group_semesters.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = request.params[:student_group_semester]
          record = group_semester_repo.find_or_create_for_group(
            group_id:     request.params[:id],
            semester_id:  attrs[:semester_id],
            students_now: attrs[:students_now] || 1,
            duration:     attrs[:duration] || 18
          )

          render_serialized(response, serializer, record, status: 201)
        end
      end
    end
  end
end
