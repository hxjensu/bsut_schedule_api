# frozen_string_literal: true

module Admin
  module Actions
    module Calendar
      # GET /admin/calendar/week_parity?date=YYYY-MM-DD
      #
      # The parity descriptor for one calendar date, computed entirely by
      # APIGeteway::WeekParity — the single place the even/odd week rule is allowed to
      # live (design decision D8, docs/superpowers/specs/
      # 2026-07-31-date-resolved-schedule-design.md). Defaults to Moscow "today"
      # (APIGeteway::Calendar::Clock.today). Informational and read-only — no admin
      # capability is meaningfully "more privileged" for a calendar lookup than any
      # other, so this uses the plain :read tier (same as every other GET-only admin
      # action; per Admin::Authorization::Policy, ALL reads are open to any
      # authenticated admin-tier account regardless of resource — only writes are
      # tiered). The whole point of this endpoint is that the admin UI stops
      # re-implementing the parity rule client-side.
      class WeekParity < Admin::Action
        authorize_as resource: "calendar", action: :read

        include Deps[
          validation_contract: "contracts.calendar.week_parity_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          date       = parse_date(date_param, response)
          return if date_param && date.nil?

          date ||= APIGeteway::Calendar::Clock.today

          descriptor = APIGeteway::WeekParity.week_descriptor(date)

          render_json(response, {
                        date: date.strftime("%Y-%m-%d"),
                        parity: descriptor[:parity],
                        iso_week: descriptor[:iso_week],
                        day_of_week: APIGeteway::WeekParity.day_of_week(date),
                        week_start: APIGeteway::WeekParity.week_start(date).strftime("%Y-%m-%d"),
                        week_end: APIGeteway::WeekParity.week_end(date).strftime("%Y-%m-%d"),
                        active_week_type_codes: APIGeteway::WeekParity.codes_for(date)
                      })
        end

        private

        def parse_date(date_param, response)
          return nil if date_param.nil?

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
