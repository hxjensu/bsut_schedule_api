# frozen_string_literal: true

module Portal
  module Actions
    module Groups
      # GET /public/groups/:group_semester_id/periods
      #
      # Read-only list of every period configured for the group-semester
      # (period_kind + its date range): semester/lecture_week/credit_week/
      # exam_session. Unlike /schedule, this does not resolve against an
      # anchor date — it lists everything configured so the client can build
      # a period-jump control. An id with no configured periods gets back an
      # empty array, not a 404.
      class Periods < Portal::Action
        include Deps[
          repo:                "repos.schedule_occurrence_repo",
          validation_contract: "contracts.groups.periods_contract",
          serializer:          "serializers.groups.periods"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          group_semester_id = request.params[:group_semester_id].to_i
          periods = repo.periods_for(group_semester_id: group_semester_id)

          render_serialized(response, serializer, { group_semester_id: group_semester_id, periods: periods })
        end
      end
    end
  end
end
