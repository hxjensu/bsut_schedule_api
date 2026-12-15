# frozen_string_literal: true

module Admin
  module Presenters
    class WeekTypePresenter < Admin::Presenter
      serializer Admin::Serializers::WeekTypeSerializer

      link(:self) { |item, ctx| ctx.url("/admin/week_types/#{item.id}") }

      affordance :create,  scope: "week_types:create",  href: "/admin/week_types",     method: "POST"
      affordance :update,  scope: "week_types:update",  href: "/admin/week_types/:id", method: "PATCH"
      affordance :destroy, scope: "week_types:delete",  href: "/admin/week_types/:id", method: "DELETE"
    end
  end
end
