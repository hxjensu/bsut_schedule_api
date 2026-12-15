# frozen_string_literal: true

module Admin
  module Presenters
    class BuildingPresenter < Admin::Presenter
      serializer Admin::Serializers::BuildingSerializer

      includes "building_type"

      link(:self) { |item, ctx| ctx.url("/admin/buildings/#{item.id}") }

      affordance :create,  scope: "buildings:create",  href: "/admin/buildings",     method: "POST"
      affordance :update,  scope: "buildings:update",  href: "/admin/buildings/:id", method: "PATCH"
      affordance :destroy, scope: "buildings:delete",  href: "/admin/buildings/:id", method: "DELETE"
    end
  end
end
