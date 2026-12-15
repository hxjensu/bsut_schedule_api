# frozen_string_literal: true

module Admin
  module Presenters
    class ActivityTypePresenter < Admin::Presenter
      serializer Admin::Serializers::ActivityTypeSerializer

      link(:self) { |item, ctx| ctx.url("/admin/activity_types/#{item.id}") }

      affordance :create,  scope: "activity_types:create",  href: "/admin/activity_types",     method: "POST"
      affordance :update,  scope: "activity_types:update",  href: "/admin/activity_types/:id", method: "PATCH"
      affordance :destroy, scope: "activity_types:delete",  href: "/admin/activity_types/:id", method: "DELETE"
    end
  end
end
