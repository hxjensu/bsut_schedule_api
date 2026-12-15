# frozen_string_literal: true

module Admin
  module Actions
    module Holidays
      class Update < Admin::Action
        include Deps[
          repo: "repos.holiday_repo",
          validation_contract: "contracts.holidays.create_contract",
          presenter: "presenters.holiday_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          id = Integer(request.params[:id], exception: false)
          return render_json(response, { error: "holiday not found" }, status: 404) unless id&.positive?

          attrs = validation_contract.call(request.params.to_h).to_h.fetch(:holiday).slice(:holiday_date, :makeup_date, :name)
          record = repo.update_checked!(id, attrs)
          return render_json(response, { error: "holiday not found" }, status: 404) unless record

          present(request, response, presenter, record)
        rescue ROM::SQL::UniqueConstraintError, Sequel::UniqueConstraintViolation
          render_json(response, { errors: { holiday_date: ["a holiday already exists on that date"] } }, status: 409)
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          status = e.is_a?(Admin::Repos::EventTransferRepo::Invalid) ? 422 : 409
          render_json(response, { errors: { e.code => ["calendar change conflicts with the timetable"] } }, status: status)
        rescue Date::Error, ArgumentError, TypeError
          render_json(response, { errors: { holiday: ["invalid date"] } }, status: 422)
        end
      end
    end
  end
end
