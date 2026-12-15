# frozen_string_literal: true

require "time"

module Portal
  module Actions
    module Groups
      # GET /portal/groups/:group_semester_id/now?datetime=
      #
      # Returns what class a student group currently has. The optional
      # `datetime` param (ISO 8601) overrides wall-clock time. When the
      # caller is authenticated as a teacher, each event's teacher list is
      # enriched with `is_me: true/false`.
      class Now < Portal::Action
        include Deps[
          repo:                "repos.room_occupancy_repo",
          validation_contract: "contracts.groups.now_contract",
          serializer:          "serializers.groups.now"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          group_semester_id = request.params[:group_semester_id].to_i
          at_param          = request.params[:datetime]
          at                = parse_datetime(at_param, response)
          return if at_param && at.nil?

          # "Now" means Moscow now: default explicitly to the fixed +03:00
          # clock rather than letting the underlying query fall back to bare
          # Time.now (server-local time).
          at ||= APIGeteway::Calendar::Clock.now

          result = repo.group_status(group_semester_id: group_semester_id, at: at)

          if current_account&.teacher?
            result = enrich_with_is_me(result, current_account.teacher_id)
          end

          render_serialized(response, serializer, result)
        end

        private

        def parse_datetime(at_param, response)
          return nil if at_param.nil?

          begin
            Time.parse(at_param)
          rescue ArgumentError, TypeError
            response.status = 422
            response.format = :json
            response.body   = { errors: { datetime: ["is not a valid datetime"] } }.to_json
            nil
          end
        end

        def enrich_with_is_me(result, teacher_id)
          enriched_events = result.current_events.map do |event|
            enriched_teachers = event.teachers.map do |t|
              t.merge("is_me" => t["id"].to_i == teacher_id)
            end
            event.class.new(**event.to_h.merge(teachers: enriched_teachers))
          end
          result.class.new(**result.to_h.merge(current_events: enriched_events))
        end
      end
    end
  end
end
