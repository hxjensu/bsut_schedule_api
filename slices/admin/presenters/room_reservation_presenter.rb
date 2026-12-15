# frozen_string_literal: true

module Admin
  module Presenters
    class RoomReservationPresenter < Admin::Presenter
      serializer Admin::Serializers::RoomReservationSerializer

      link(:self) { |r, ctx| ctx.url("/admin/room_reservations/#{r.id}") }
      link(:room) { |r, ctx| ctx.url("/admin/rooms/#{r.room_id}") }

      affordance :create,  scope: "room_reservations:create",
                 href: "/admin/room_reservations",     method: "POST"
      affordance :update,  scope: "room_reservations:update",
                 href: "/admin/room_reservations/:id", method: "PATCH"
      affordance :destroy, scope: "room_reservations:delete",
                 href: "/admin/room_reservations/:id", method: "DELETE"
    end
  end
end
