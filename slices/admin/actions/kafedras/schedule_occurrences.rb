# frozen_string_literal: true

module Admin
  module Actions
    module Kafedras
      # GET /admin/kafedras/:kafedra_id/schedule/occurrences?date=YYYY-MM-DD
      #
      # Staff-only, date-resolved department timetable. The final repository
      # filter is by each event's actual department ownership, not merely by a
      # group-semester that happens to include a department stream.
      class ScheduleOccurrences < Admin::Action
        authorize_as resource: "kafedras", action: :read

        include Deps[
          repo: "repos.aggregate_schedule_occurrence_repo",
          validation_contract: "contracts.kafedras.schedule_occurrences_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          kafedra_id = request.params[:kafedra_id].to_i
          faculty_id = repo.faculty_id_for_kafedra(kafedra_id)
          return render_json(response, { error: "kafedra not found" }, status: 404) unless faculty_id
          return render_json(response, { error: "forbidden" }, status: 403) unless permitted?(kafedra_id, faculty_id)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          window = repo.window_for_kafedra(kafedra_id: kafedra_id, anchor: anchor || APIGeteway::Calendar::Clock.today)
          render_json(response, Admin::Serializers::OccurrenceWindowSerializer.call(window))
        end

        private

        def permitted?(kafedra_id, faculty_id)
          return true if current_account.super_admin? || current_account.scheduler?
          return current_account.scopes_kafedra?(kafedra_id) if current_account.kafedra_admin?

          current_account.faculty_admin? && current_account.scopes_faculty?(faculty_id)
        end

        def parse_date(date_param, response)
          return nil if date_param.nil?

          APIGeteway::Calendar::Clock.anchor(date_param)
        rescue ArgumentError, TypeError
          render_json(response, { errors: { date: ["is not a valid date"] } }, status: 422)
          nil
        end
      end
    end
  end
end
