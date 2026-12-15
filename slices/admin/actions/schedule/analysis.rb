# frozen_string_literal: true

module Admin
  module Actions
    module Schedule
      class Analysis < Admin::Action
        authorize_as resource: "schedule_analysis", action: :read

        include Deps[
          analyzer: "scheduling.analyze_published_schedule",
          validation_contract: "contracts.schedule.analysis_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          report = analyzer.call(
            semester_id: request.params[:semester_id].to_i,
            faculty_id: request.params[:faculty_id]&.to_i
          )
          render_json(response, report, status: 200)
        end
      end
    end
  end
end
