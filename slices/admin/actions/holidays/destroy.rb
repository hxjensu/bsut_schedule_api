# frozen_string_literal: true

module Admin
  module Actions
    module Holidays
      class Destroy < Admin::Action
        include Deps[
          repo:                "repos.holiday_repo",
          validation_contract: "contracts.holidays.destroy_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          deleted = repo.delete_checked!(request.params[:id])

          unless deleted
            response.status = 404
            response.body   = { error: "holiday not found" }.to_json
            return
          end

          Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY] = deleted.to_h

          response.status = 204
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          response.status = e.is_a?(Admin::Repos::EventTransferRepo::Invalid) ? 422 : 409
          response.body = { errors: { e.code => ["calendar change conflicts with the timetable"] } }.to_json
        end
      end
    end
  end
end
