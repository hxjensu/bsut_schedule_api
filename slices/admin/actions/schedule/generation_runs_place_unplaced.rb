# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class GenerationRunsPlaceUnplaced < Admin::Action
        authorize_as resource: "schedule_generation_runs", action: :update

        include Deps[
          placer: "scheduling.place_unplaced_lesson",
          validation_contract: "contracts.schedule.generation_runs.place_unplaced_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attributes = request.params[:unplaced_edit]
          result = placer.call(
            run_id: request.params[:id], requirement_key: request.params[:requirement_key],
            requested_by_account_id: current_account.id,
            ordinal: request.params[:ordinal], subgroup: request.params[:subgroup],
            expected_revision: attributes[:revision], weekday: attributes[:weekday], slot: attributes[:slot],
            room: attributes[:room], week_type: attributes[:week_type]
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
                   when :not_found, :unplaced_lesson_not_found then 404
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
