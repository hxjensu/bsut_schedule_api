# frozen_string_literal: true

module Admin
  module Actions
    module ScheduleEvents
      # POST /admin/schedule_events/from_recommendation
      # Accepts a recommendation payload and creates schedule events for the load
      # requirement and all stream-sibling requirements in one transaction.
      class FromRecommendation < Admin::Action
        # SCHEDULE tier. `load_requirement_ids` can span several kafedras' load, so
        # ScopeResolver#multi_owner_groups resolves one owner list per id and requires the
        # caller to be in-scope for *every* one — a scoped kafedra_admin/faculty_admin can
        # accept a recommendation only when all of it falls within their own scope;
        # `scheduler` keeps unconditional access, same as every other SCHEDULE-tier write.
        authorize_as resource: "schedule_events", action: :create

        include Deps[
          create_op:           "scheduling.create_schedule_event_for_stream",
          validation_contract: "contracts.schedule_events.from_recommendation_contract",
          presenter:           "presenters.schedule_event_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          rec    = build_recommendation(request.params[:recommendation])
          result = create_op.call(recommendation: rec)

          case result
          when Success
            present(request, response, presenter, result.value!, status: 201)
          when Failure
            code, msg = result.failure
            # 409 Conflict for slot_taken (concurrent accept race); 422 for all other failures.
            response.status = code == :slot_taken ? 409 : 422
            response.body = { errors: { code => msg } }.to_json
          end
        end

        private

        def build_recommendation(params)
          specific_date = params[:specific_date] && Date.parse(params[:specific_date].to_s)

          Admin::Scheduling::Values::Recommendation.new(
            score:                    params[:score]&.to_f || 0.0,
            # A one-off placement owns its weekday: derive it so the stored row stays
            # consistent with the date no matter what the client sent.
            day_of_week:              specific_date ? APIGeteway::WeekParity.day_of_week(specific_date) : params[:day_of_week].to_i,
            specific_date:            specific_date,
            time_slot_id:             params[:time_slot_id].to_i,
            call_number:              params[:call_number].to_i,
            week_type_id:             params[:week_type_id].to_i,
            week_type_code:           params[:week_type_code].to_s,
            event_room_ids:           Array(params[:event_room_ids]).map(&:to_i).uniq,
            room_id:                  params[:room_id] ? params[:room_id].to_i : nil,
            teacher_on_kafedra_ids:   Array(params[:teacher_on_kafedra_ids]).map(&:to_i),
            group_semester_ids:       Array(params[:group_semester_ids]).map(&:to_i),
            load_requirement_ids:     Array(params[:load_requirement_ids]).map(&:to_i),
            pair_event_id:            params[:pair_event_id]&.to_i,
            is_day_edge:              params[:is_day_edge] == true || params[:is_day_edge] == "true",
            week_type_recommendation: params[:week_type_recommendation]&.to_sym || :both,
            subgroup_number:          params[:subgroup_number]&.to_i || 0
          )
        end
      end
    end
  end
end
