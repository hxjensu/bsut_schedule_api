# frozen_string_literal: true

module Admin
  module Actions
    module Faculties
      # GET /admin/faculties/:faculty_id/schedule/occurrences?date=YYYY-MM-DD
      #
      # Staff-only, date-resolved aggregate timetable. The legacy sibling route
      # remains semester-grid based for compatibility.
      class ScheduleOccurrences < Admin::Action
        authorize_as resource: "faculties", action: :read

        include Deps[
          repo: "repos.aggregate_schedule_occurrence_repo",
          validation_contract: "contracts.faculties.schedule_occurrences_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          faculty_id = request.params[:faculty_id].to_i
          return render_json(response, { error: "faculty not found" }, status: 404) unless repo.faculty_exists?(faculty_id)
          return render_json(response, { error: "forbidden" }, status: 403) unless permitted?(faculty_id)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          window = repo.window_for_faculty(faculty_id: faculty_id, anchor: anchor || APIGeteway::Calendar::Clock.today)
          render_json(response, Admin::Serializers::OccurrenceWindowSerializer.call(window))
        end

        private

        def permitted?(faculty_id)
          return true if current_account.super_admin? || current_account.scheduler?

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
