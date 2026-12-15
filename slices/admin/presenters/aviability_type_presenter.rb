# frozen_string_literal: true

module Admin
  module Presenters
    class AviabilityTypePresenter < Admin::Presenter
      serializer Admin::Serializers::AviabilityTypeSerializer

      link(:self) { |item, ctx| ctx.url("/admin/aviability_types/#{item.id}") }

      affordance :create,  scope: "aviability_types:create",  href: "/admin/aviability_types",     method: "POST"
      affordance :update,  scope: "aviability_types:update",  href: "/admin/aviability_types/:id", method: "PATCH"
      affordance :destroy, scope: "aviability_types:delete",  href: "/admin/aviability_types/:id", method: "DELETE"
    end
  end
end
