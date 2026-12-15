# frozen_string_literal: true

require "api_geteway/queries/dated_assignments"

module Admin
  module Actions
    module ScheduleEvents
      class AssignmentCandidates < Admin::Action
        include Deps[repo: "repos.schedule_event_repo", events: "relations.schedule_events", validation_contract: "contracts.event_transfers.assignment_candidates_contract"]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id = Integer(request.params[:id], exception: false)
          return render_json(response, { error: "schedule event not found" }, status: 404) unless id&.positive? && repo.load_one(id)

          authorizer.authorize!(current_account, resource: "event_transfers", action: :create, params: { id: id })
          values = validation_contract.call(request.params.to_h).to_h
          query = APIGeteway::Queries::DatedAssignments.new(events)
          rows = values.key?(:ids) ? query.choices(kind: values[:kind], ids: values[:ids]) : query.search(kind: values[:kind], query: values[:q].strip)
          if values.key?(:ids) && rows.length != values[:ids].length
            return render_json(response, { errors: { ids: ["an assignment is no longer available"] } }, status: 422)
          end
          render_json(response, { data: rows })
        rescue Admin::Authorization::Forbidden
          render_json(response, { error: "forbidden" }, status: 403)
        end
      end
    end
  end
end
