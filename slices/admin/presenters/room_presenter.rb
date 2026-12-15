# frozen_string_literal: true

module Admin
  module Presenters
    class RoomPresenter < Admin::Presenter
      serializer Admin::Serializers::RoomSerializer

      includes "building", "room_type"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)             { |r, ctx| ctx.url("/admin/rooms/#{r.id}") }

      # Admin: schedule for this room
      link(:schedule)         { |r, ctx| ctx.url("/admin/rooms/#{r.id}/schedule") }

      # Public portal — open availability data
      link(:public_schedule)  { |r, ctx| ctx.url("/public/rooms/#{r.id}/schedule") }
      link(:public_occupancy) { |r, ctx| ctx.url("/public/rooms/#{r.id}/occupancy") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "rooms:create",  href: "/admin/rooms",     method: "POST"
      affordance :update,  scope: "rooms:update",  href: "/admin/rooms/:id", method: "PATCH"
      affordance :destroy, scope: "rooms:delete",  href: "/admin/rooms/:id", method: "DELETE"
    end
  end
end
