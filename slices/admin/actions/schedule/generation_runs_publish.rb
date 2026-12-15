# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GenerationRunsPublish < Admin::Action
        authorize_as resource: "schedule_publication", action: :update

        include Deps[
          publisher: "scheduling.publish_schedule_generation",
          validation_contract: "contracts.schedule.generation_runs.publish_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = request.params[:generation_run]
          result = publisher.call(run_id: request.params[:id], expected_revision: attrs[:revision],
                                  accepted_keys: attrs[:accepted_keys], actor_id: current_account.id)
          if result.success?
            data = result.value!
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = data[:id]
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = {
              status: data[:status], published_count: data[:published_count],
              batch_count: data[:batch_count], remaining_count: data[:remaining_count], revision: data[:revision],
              published_changes: data[:audit_changes]
            }
            return render_json(response, { data: data.except(:audit_changes) }, status: 200)
          end

          code, = result.failure
          status = case code
                   when :not_found then 404
                   when :revision_conflict, :stale_source, :not_publishable, :conflicts,
                     :empty_proposal, :placement_conflict then 409
                   when :invalid_selection then 422
                   else 503
                   end
          render_json(response, { error: code.to_s }, status:)
        end
      end
    end
  end
end
