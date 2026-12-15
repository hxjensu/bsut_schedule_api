# frozen_string_literal: true

module Admin
  module Presenters
    class BuildingTypePresenter < Admin::Presenter
      serializer Admin::Serializers::BuildingTypeSerializer

      link(:self) { |item, ctx| ctx.url("/admin/building_types/#{item.id}") }

      affordance :create,  scope: "building_types:create",  href: "/admin/building_types",     method: "POST"
      affordance :update,  scope: "building_types:update",  href: "/admin/building_types/:id", method: "PATCH"
      affordance :destroy, scope: "building_types:delete",  href: "/admin/building_types/:id", method: "DELETE"
    end
  end
end
