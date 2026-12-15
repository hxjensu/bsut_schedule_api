# frozen_string_literal: true

module Admin
  module Actions
    module Schedules
      # GET /admin/schedule/occurrences?date=YYYY-MM-DD
      # Whole-university read is limited to global scheduling roles.
      class UniversityOccurrences < Admin::Action
        authorize_as resource: "faculties", action: :read

        include Deps[
          repo: "repos.aggregate_schedule_occurrence_repo",
          validation_contract: "contracts.schedules.university_occurrences_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)
          return render_json(response, { error: "forbidden" }, status: 403) unless permitted?

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          window = repo.window_for_university(anchor: anchor || APIGeteway::Calendar::Clock.today)
          render_json(response, Admin::Serializers::OccurrenceWindowSerializer.call(window))
        end

        private

        def permitted?
          current_account.super_admin? || current_account.scheduler?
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
