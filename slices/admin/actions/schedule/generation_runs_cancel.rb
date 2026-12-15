# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GenerationRunsCancel < Admin::Action
        authorize_as resource: "schedule_generation_runs", action: :update

        include Deps[
          jobs: "repos.schedule_generation_run_repo",
          validation_contract: "contracts.schedule.generation_runs.show_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          return render_json(response, { error: "not_cancellable" }, status: 409) unless
            jobs.cancel(id: request.params[:id], requested_by_account_id: current_account.id)

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = request.params[:id]
          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_AFTER_DATA_KEY] = { status: "cancelled" }
          render_json(response, { data: { id: request.params[:id], status: "cancelled" } }, status: 200)
        end
      end
    end
  end
end
