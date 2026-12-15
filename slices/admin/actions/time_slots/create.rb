# frozen_string_literal: true

module Admin
  module Actions
    module TimeSlots
      class Create < Admin::Action
        include Deps[
          repo: "repos.time_slot_repo",
          validation_contract: "contracts.time_slots.create_contract",
          presenter: "presenters.time_slot_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          data = request.params[:time_slot].to_h
          data[:start_time] = Time.parse(data[:start_time])
          data[:end_time] = Time.parse(data[:end_time])

          time_slot = repo.create(repo.writable(data))

          present(request, response, presenter, time_slot, status: 201)
        end
      end
    end
  end
end
