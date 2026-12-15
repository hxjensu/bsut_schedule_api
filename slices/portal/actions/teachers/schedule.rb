# frozen_string_literal: true

module Portal
  module Actions
    module Teachers
      # GET /public/teachers/:teacher_id/schedule?date=
      #
      # Returns the current+next-week occurrence window for every
      # group-semester this teacher teaches whose 'semester' period covers the
      # anchor date. meta carries a `semesters` array (plural) rather than a
      # single `semester`, since a teacher can span group-semesters with
      # different windows.
      class Schedule < Portal::Action
        include Deps[
          repo:                "repos.schedule_occurrence_repo",
          validation_contract: "contracts.teachers.schedule_contract",
          serializer:          "serializers.teachers.schedule"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          teacher_id = request.params[:teacher_id].to_i
          window = repo.window_for_teacher(teacher_id: teacher_id, anchor: anchor)
          group_semester_ids = window.occurrences.map(&:group_semester_id).uniq
          semesters = repo.semesters_for(group_semester_ids: group_semester_ids, anchor: anchor)

          render_serialized(response, serializer, { window: window, semesters: semesters })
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
