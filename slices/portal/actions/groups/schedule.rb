# frozen_string_literal: true

module Portal
  module Actions
    module Groups
      # GET /public/groups/:group_semester_id/schedule?date=
      #
      # Returns the current+next-week occurrence window for the given
      # group-semester, anchored on `date` (Moscow "today" when absent).
      # When the group-semester has no 'semester' period covering the anchor
      # date, responds 200 with meta.semester: null and empty
      # occurrences/transfers/holidays (design decision D2) — this is
      # deliberately NOT a 404.
      class Schedule < Portal::Action
        include Deps[
          repo:                "repos.schedule_occurrence_repo",
          validation_contract: "contracts.groups.schedule_contract",
          serializer:          "serializers.groups.schedule"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          group_semester_id = request.params[:group_semester_id].to_i
          semester = repo.semester_for(group_semester_id: group_semester_id, anchor: anchor)
          window = repo.window_for_group_semester(group_semester_id: group_semester_id, anchor: anchor)

          render_serialized(response, serializer, { window: window, semester: semester })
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
