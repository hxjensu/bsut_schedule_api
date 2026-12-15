# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GenerationRunsEditProposal < Admin::Action
        authorize_as resource: "schedule_generation_runs", action: :update

        include Deps[
          editor: "scheduling.update_generation_proposal",
          validation_contract: "contracts.schedule.generation_runs.edit_proposal_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = request.params[:proposal_edit]
          result = editor.call(
            run_id: request.params[:id], proposal_key: request.params[:proposal_key],
            requested_by_account_id: current_account.id,
            expected_revision: attrs[:revision], weekday: attrs[:weekday], slot: attrs[:slot], room: attrs[:room],
            week_type: attrs[:week_type]
          )
          if result.success?
            data = result.value!
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = data[:id]
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = {
              status: data[:status], revision: data[:revision], error_count: data[:error_count]
            }
            return render_json(response, { data: }, status: 200)
          end

          code, = result.failure
          status = case code
                   when :not_found, :proposal_row_not_found then 404
                   when :revision_conflict, :stale_source, :not_editable then 409
                   when :invalid_placement then 422
                   else 503
                   end
          render_json(response, { error: code.to_s }, status:)
        end
      end
    end
  end
end
