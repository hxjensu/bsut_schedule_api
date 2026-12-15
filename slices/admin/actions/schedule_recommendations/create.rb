# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleRecommendations
      # POST /admin/schedule_recommendations
      # Body: { schedule_recommendation: { student_group_semester_id:, day_of_week:, time_slot_id:, split_threshold?: } }
      #
      # Slot-first recommendation flow: given a group + empty timetable cell, returns
      # viable placement candidates for every requirement of that group that still has
      # hours remaining, enriched with subject name, activity type, teacher names, and
      # room names so the admin grid can display candidates without extra round-trips.
      #
      # Each placement in the response carries the full accept payload needed to call
      # POST /admin/schedule_events/from_recommendation directly.
      #
      # Tier :schedule — scheduler role globally, or scoped kafedra_admin for their load.
      class Create < Admin::Action
        # No authorize_as override needed — the class name already infers exactly this
        # (resource: "schedule_recommendations", action: :create). A stale `action: :write`
        # override used to sit here, silently forcing the GLOBAL/super_admin-only default
        # instead of the SCHEDULE tier this resource actually declares (security review
        # 2026-07-12 P4) — removed rather than "fixed" since inference already gives the
        # right answer.

        include Deps[
          recommend_for_slot:  "scheduling.recommend_placements_for_slot",
          period_repo:         "repos.student_group_semester_period_repo",
          validation_contract: "contracts.schedule_recommendations.create_contract",
          serializer:          "serializers.scheduling.slot_recommendations"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          params = request.params[:schedule_recommendation]
          period_kind = params[:period].to_s
          if APIGeteway::WeekParity::SPECIAL_PERIOD_KINDS.include?(period_kind) &&
             !period_repo.configured?(student_group_semester_id: params[:student_group_semester_id].to_i, period_kind:)
            return render_json(response, { errors: { period: ["period dates are not configured"] } }, status: 422)
          end

          handle_operation_result(
            response,
            recommend_for_slot.call(
              student_group_semester_id: params[:student_group_semester_id].to_i,
              day_of_week:               params[:day_of_week].to_i,
              time_slot_id:              params[:time_slot_id].to_i,
              split_threshold:           params[:split_threshold]&.to_i,
              period_kind:                period_kind.presence
            ),
            serializer: serializer
          )
        end
      end
    end
  end
end
