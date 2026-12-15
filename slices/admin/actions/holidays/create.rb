# frozen_string_literal: true

module Admin
  module Actions
    module Holidays
      class Create < Admin::Action
        include Deps[
          repo:                "repos.holiday_repo",
          validation_contract: "contracts.holidays.create_contract",
          presenter:           "presenters.holiday_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = validation_contract.call(request.params.to_h).to_h.fetch(:holiday).slice(:holiday_date, :makeup_date, :name).merge(created_by_id: current_account.id)
          attrs[:makeup_date] = nil if attrs[:makeup_date].to_s.strip.empty?
          record = repo.create_checked!(attrs)
          present(request, response, presenter, record, status: 201)
        rescue ROM::SQL::UniqueConstraintError, Sequel::UniqueConstraintViolation
          response.status = 409
          response.body   = { error: "a holiday already exists on that date" }.to_json
        rescue Admin::Repos::EventTransferRepo::MutationError => e
          response.status = e.is_a?(Admin::Repos::EventTransferRepo::Invalid) ? 422 : 409
          response.body = { errors: { e.code => ["calendar change conflicts with the timetable"] } }.to_json
        end
      end
    end
  end
end
