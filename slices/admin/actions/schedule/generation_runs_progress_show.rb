# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GenerationRunsProgressShow < Admin::Action
        authorize_as resource: "schedule_generation_runs", action: :read

        include Deps[
          repo: "repos.schedule_generation_run_repo",
          validation_contract: "contracts.schedule.generation_runs.show_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          params = request.params.to_h
          has_cursor = params.key?(:after) || params.key?("after")
          after_value = params[:after] || params["after"]
          after = has_cursor ? Integer(after_value, exception: false) : nil
          if has_cursor && (after.nil? || after.negative?)
            return render_json(response, { error: "invalid progress cursor" }, status: 422)
          end

          run = repo.fetch_progress(request.params[:id], requested_by_account_id: current_account.id)
          return render_json(response, { error: "generation run not found" }, status: 404) unless run

          sequence = run[:event_sequence].to_i
          data = { event_sequence: sequence, changed: after.nil? || sequence > after }
          if data[:changed]
            data.merge!(status: run[:status], phase: run[:phase], progress: run[:progress] || {})
          end
          render_json(response, { data: }, status: 200)
        end
      end
    end
  end
end
