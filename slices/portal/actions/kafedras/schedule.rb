# frozen_string_literal: true

module Portal
  module Actions
    module Kafedras
      # GET /public/kafedras/:kafedra_id/schedule?date=
      #
      # Returns the current+next-week occurrence window for the union of every
      # schedule-present group-semester taught by this kafedra whose
      # 'semester' period covers the anchor date (design decision D7 — a
      # kafedra spans groups with different semester windows, so meta.semester
      # is always null here, no single kafedra-level semester exists).
      class Schedule < Portal::Action
        include Deps[
          repo:                "repos.schedule_occurrence_repo",
          validation_contract: "contracts.kafedras.schedule_contract",
          serializer:          "serializers.kafedras.schedule"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          kafedra_id = request.params[:kafedra_id].to_i
          window = repo.window_for_kafedra(kafedra_id: kafedra_id, anchor: anchor)

          render_serialized(response, serializer, { window: window })
        end

        private

        def parse_date(date_param, response)
          APIGeteway::Calendar::Clock.anchor(date_param)
        rescue ArgumentError, TypeError
          response.status = 422
          response.format = :json
          response.body   = { errors: { date: ["is not a valid date"] } }.to_json
          nil
        end
      end
    end
  end
end
