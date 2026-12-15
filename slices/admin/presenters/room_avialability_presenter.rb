# frozen_string_literal: true

module Admin
  module Presenters
    class RoomAvialabilityPresenter < Admin::Presenter
      serializer Admin::Serializers::RoomAvialabilitySerializer

      includes "room", "aviability_type"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)             { |ra, ctx| ctx.url("/admin/room_avialabilities/#{ra.id}") }

      # Navigate to the room this availability window belongs to
      link(:room)             { |ra, ctx| ctx.url("/admin/rooms/#{ra.room_id}") }

      # Public portal — room occupancy visible without auth
      link(:public_occupancy) { |ra, ctx| ctx.url("/public/rooms/#{ra.room_id}/occupancy") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "room_avialabilities:create",  href: "/admin/room_avialabilities",     method: "POST"
      affordance :update,  scope: "room_avialabilities:update",  href: "/admin/room_avialabilities/:id", method: "PATCH"
      affordance :destroy, scope: "room_avialabilities:delete",  href: "/admin/room_avialabilities/:id", method: "DELETE"
    end
  end
end
