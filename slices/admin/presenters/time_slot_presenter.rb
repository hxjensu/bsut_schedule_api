# frozen_string_literal: true

module Admin
  module Presenters
    class TimeSlotPresenter < Admin::Presenter
      serializer Admin::Serializers::TimeSlotSerializer

      link(:self) { |item, ctx| ctx.url("/admin/time_slots/#{item.id}") }

      affordance :create,  scope: "time_slots:create",  href: "/admin/time_slots",     method: "POST"
      affordance :update,  scope: "time_slots:update",  href: "/admin/time_slots/:id", method: "PATCH"
      affordance :destroy, scope: "time_slots:delete",  href: "/admin/time_slots/:id", method: "DELETE"
    end
  end
end
