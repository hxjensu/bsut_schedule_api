# frozen_string_literal: true

module Admin
  module Actions
    module TimeSlots
      class Update < Admin::Action
        include Deps[
          repo: "repos.time_slot_repo",
          validation_contract: "contracts.time_slots.update_contract",
          presenter: "presenters.time_slot_presenter"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          attrs = request.params[:time_slot].to_h
          attrs[:start_time] = Time.parse(attrs[:start_time]) if attrs[:start_time]
          attrs[:end_time] = Time.parse(attrs[:end_time]) if attrs[:end_time]

          time_slot = repo.update_with_associations(request.params[:id], attrs)

          unless time_slot
            response.status = 404
            response.body = { error: "Time slot not found" }.to_json
            return
          end

          present(request, response, presenter, time_slot)
        end
      end
    end
  end
end
