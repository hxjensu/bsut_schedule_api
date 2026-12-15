# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      # DELETE /admin/student_group_semesters/:id/load
      #
      # Removes the entire load distribution (curriculum_streams + their
      # study_load_requirements, teaching_assignments, and schedule_events — via
      # ON DELETE CASCADE) for the given group-semester. Returns the deleted
      # streams as a JSON:API collection (snapshot taken before deletion).
      #
      # Authorization mirrors the create (load) endpoint:
      #   - super_admin: unrestricted
      #   - faculty_admin / kafedra_admin: may not delete if any stream in the
      #     distribution belongs to a kafedra outside their scope → 403
      # Returns 404 when no load distribution exists for the group-semester.
      class LoadDestroy < Admin::Action
        # See Load — same fix, same rationale (security review 2026-07-12 P4).
        authorize_as resource: "student_group_semester_load", action: :delete

        include Deps[
          operation:           "load.delete_for_group_semester",
          stream_repo:         "repos.curriculum_stream_repo",
          validation_contract: "contracts.student_group_semesters.destroy_contract",
          serializer:          "serializers.curriculum_streams.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          group_semester_id = request.params[:id].to_i

          # kafedra_admin scope check: none of the existing streams may belong to
          # a kafedra outside the admin's scope. Uses the same all-or-nothing guard
          # as the create (load) endpoint.
          if current_account.kafedra_admin?
            streams = stream_repo.by_group(group_semester_id: group_semester_id)
            out_of_scope = streams.reject { |s| current_account.scopes_kafedra?(s.kafedra_id) }
            if out_of_scope.any?
              response.status = 403
              response.body = { errors: [{ detail: "forbidden: one or more kafedras out of scope" }] }.to_json
              return
            end
          end

          result = operation.call(group_semester_id: group_semester_id)

          if result.success?
            deleted = result.value!
            if deleted.empty?
              response.status = 404
              response.body = { errors: [{ detail: "no load distribution found for this group-semester" }] }.to_json
            else
              render_serialized(response, serializer, deleted, status: 200)
            end
          else
            response.status = 422
            response.body = { errors: [{ detail: result.failure.last }] }.to_json
          end
        end
      end
    end
  end
end
