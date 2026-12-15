# frozen_string_literal: true

module Portal
  module Actions
    module Faculties
      # GET /public/faculties/:faculty_id/groups?date=
      #
      # Returns the groups in this faculty whose OWN configured 'semester'
      # period covers the anchor date (Moscow "today" when `date` is absent).
      class Groups < Portal::Action
        include Deps[
          repo:                "repos.student_group_repo",
          validation_contract: "contracts.faculties.groups_contract",
          serializer:          "serializers.faculties.groups"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          date_param = request.params[:date]
          anchor = parse_date(date_param, response)
          return if date_param && anchor.nil?

          groups = repo.active_for_faculty(faculty_id: request.params[:faculty_id], date: anchor)
          render_serialized(response, serializer, { groups: groups, anchor_date: anchor })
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
