# frozen_string_literal: true

module Admin
  module Presenters
    class EventTeacherPresenter < Admin::Presenter
      serializer Admin::Serializers::EventTeacherSerializer

      link(:self) { |item, ctx| ctx.url("/admin/event_teachers/#{item.id}") }

      affordance :create,  scope: "event_teachers:create",  href: "/admin/event_teachers",     method: "POST"
      affordance :update,  scope: "event_teachers:update",  href: "/admin/event_teachers/:id", method: "PATCH"
      affordance :destroy, scope: "event_teachers:delete",  href: "/admin/event_teachers/:id", method: "DELETE"
    end
  end
end
