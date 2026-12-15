# frozen_string_literal: true

module Admin
  module Presenters
    class SubjectPresenter < Admin::Presenter
      serializer Admin::Serializers::SubjectSerializer

      link(:self) { |item, ctx| ctx.url("/admin/subjects/#{item.id}") }

      affordance :create,  scope: "subjects:create",  href: "/admin/subjects",     method: "POST"
      affordance :update,  scope: "subjects:update",  href: "/admin/subjects/:id", method: "PATCH"
      affordance :destroy, scope: "subjects:delete",  href: "/admin/subjects/:id", method: "DELETE"
    end
  end
end
