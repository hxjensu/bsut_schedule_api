# frozen_string_literal: true

module Admin
  module Actions
    module EventRooms
      # POST /admin/event_rooms  { "event_room": { "event_id": 1, "room_id": 2 } }
      #
      # Attaches an ADDITIONAL room to a schedule event. The event's primary room
      # stays in schedule_events.room_id and is not represented here, so attaching
      # the primary room again is rejected rather than silently duplicating it.
      #
      # Deliberately does NOT use the shared `create_resource` helper: that helper
      # persists `request.params[key]` — the raw, unvalidated request hash — which is
      # the mass-assignment defect recorded for the other admin create actions. This
      # action persists the CONTRACT OUTPUT instead, so no client-supplied extra key
      # (id, created_at, …) can reach the insert.
      class Create < Admin::Action
        authorize_as resource: "schedule_events", action: :update

        include Deps[
          repo:                "repos.event_room_repo",
          event_repo: "repos.schedule_event_repo",
          validation_contract: "contracts.event_rooms.create_contract"
        ]

        def handle(request, response)
          validation = validation_contract.call(request.params.to_h)
          return render_json(response, { errors: validation.errors.to_h }, status: 422) if validation.failure?

          attrs    = validation.to_h[:event_room]
          event_id = attrs[:event_id]
          room_id  = attrs[:room_id]

          return render_json(response, { error: "Schedule event not found" }, status: 404) unless repo.event_exists?(event_id)
          return render_json(response, { error: "Room not found" }, status: 404) unless repo.room_exists?(room_id)

          if repo.primary_room_id(event_id) == room_id
            return render_json(response, {
              errors: { room_id: ["is already the primary room of this event"] }
            }, status: 422)
          end

          # The primary room (schedule_events.room_id) counts toward the limit, so the
          # number of ADDITIONAL rooms allowed is one fewer.
          if repo.for_event(event_id).length >= APIGeteway::EventLimits::MAX_ROOMS - 1
            return render_json(response, {
              errors: { base: ["event already has the maximum of #{APIGeteway::EventLimits::MAX_ROOMS} rooms"] }
            }, status: 422)
          end

          if repo.exists?(event_id: event_id, room_id: room_id)
            return render_json(response, {
              errors: { room_id: ["is already attached to this event"] }
            }, status: 422)
          end

          record = event_repo.with_placement_lock { repo.create(event_id: event_id, room_id: room_id) }
          render_json(response, { data: serialize(record) }, status: 201)
        end

        private

        def serialize(record)
          { id: record[:id], event_id: record[:event_id], room_id: record[:room_id] }
        end
      end
    end
  end
end
