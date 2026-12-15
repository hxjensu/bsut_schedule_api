# frozen_string_literal: true

module Admin
  module Actions
    module Holidays
      class Index < Admin::Action
        include Deps[
          repo:                "repos.holiday_repo",
          validation_contract: "contracts.holidays.index_contract",
          presenter:           "presenters.holiday_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          holidays = if request.params[:from] || request.params[:to]
                       repo.in_range(from: Date.iso8601(request.params[:from].to_s),
                                     to: Date.iso8601(request.params[:to].to_s))
                     else
                       repo.all_recent(
                         page:     (request.params[:page] || 1).to_i,
                         per_page: (request.params[:per_page] || 50).to_i
                       )
                     end
          present(request, response, presenter, holidays)
        rescue Date::Error, ArgumentError
          response.status = 422
          response.body = { errors: { date_range: ["must be a valid date range"] } }.to_json
        end
      end
    end
  end
end
