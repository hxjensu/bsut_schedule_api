# frozen_string_literal: true

module Admin
  module Actions
    module Calendar
      class UpdateWeekParity < Admin::Action
        authorize_as resource: "week_parity_calendar", action: :update
        include Deps[week_types: "relations.week_types", event_repo: "repos.schedule_event_repo"]

        def handle(request, response)
          date = Date.iso8601(request.params[:date].to_s)
          code = request.params[:parity].to_s
          return render_json(response, { errors: { parity: ["invalid parity"] } }, status: 422) unless %w[odd even].include?(code)
          mode = request.params[:mode].to_s
          mode = "week" if mode.empty?
          return render_json(response, { errors: { mode: ["invalid mode"] } }, status: 422) unless %w[week following].include?(mode)

          monday = APIGeteway::WeekParity.week_start(date)
          db = week_types.dataset.db
          event_repo.with_placement_lock do
            db.get(Sequel.function(:pg_advisory_xact_lock, 1835625579, 2))
            if mode == "following"
              db[:week_parity_anchors].where { week_start > monday }.delete
              db[:week_parity_overrides].where { week_start >= monday }.delete
            end
            table = db[mode == "following" ? :week_parity_anchors : :week_parity_overrides]
            table.insert_conflict(target: :week_start, update: { code: code }).insert(week_start: monday, code: code)
          end
          render_json(response, { week_start: monday.iso8601, parity: code }, status: 200)
        rescue Date::Error, ArgumentError, TypeError
          render_json(response, { errors: { date: ["invalid date"] } }, status: 422)
        end
      end
    end
  end
end
