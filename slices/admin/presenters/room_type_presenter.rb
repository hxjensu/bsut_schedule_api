# frozen_string_literal: true

module Admin
  module Presenters
    class RoomTypePresenter < Admin::Presenter
      serializer Admin::Serializers::RoomTypeSerializer

      includes "activity_type"

      link(:self) { |item, ctx| ctx.url("/admin/room_types/#{item.id}") }

      affordance :create,  scope: "room_types:create",  href: "/admin/room_types",     method: "POST"
      affordance :update,  scope: "room_types:update",  href: "/admin/room_types/:id", method: "PATCH"
      affordance :destroy, scope: "room_types:delete",  href: "/admin/room_types/:id", method: "DELETE"
    end
  end
end
