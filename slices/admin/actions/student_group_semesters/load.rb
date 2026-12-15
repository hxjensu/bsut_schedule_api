# frozen_string_literal: true

module Admin
  module Actions
    module StudentGroupSemesters
      class Load < Admin::Action
        # Was `resource: "curriculum_streams", action: :write` — :write isn't a real
        # WRITE_MATRIX key (silently GLOBAL/super_admin-only), and even a correct action
        # symbol would have resolved owners against the wrong id (:id here is the
        # group_semester, not a curriculum_stream) — see Policy::WRITE_MATRIX's
        # "student_group_semester_load" entry for the full rationale (security review
        # 2026-07-12 P4). The kafedra_admin scope check below is the real gate; this
        # only needs to admit faculty_admin/kafedra_admin/scheduler/super_admin.
        authorize_as resource: "student_group_semester_load", action: :create

        include Deps[
          operation: "load.create_for_group_semester",
          validation_contract: "contracts.student_group_semesters.load_contract",
          serializer: "serializers.curriculum_streams.index"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          streams = request.params[:streams] || []

          # kafedra_admin scope check: each stream's kafedra must be in their scope
          if current_account.kafedra_admin?
            out_of_scope = streams.reject { |s| current_account.scopes_kafedra?(s[:kafedra_id].to_i) }
            if out_of_scope.any?
              response.status = 403
              response.body = { errors: [{ detail: "forbidden: one or more kafedras out of scope" }] }.to_json
              return
            end
          end

          result = operation.call(
            group_semester_id: request.params[:id],
            streams: streams
          )

          if result.success?
            render_serialized(response, serializer, result.value!, status: 201)
          else
            response.status = 422
            response.body = { errors: [{ detail: result.failure.last }] }.to_json
          end
        end
      end
    end
  end
end
