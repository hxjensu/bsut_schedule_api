# frozen_string_literal: true

module Admin
  module Presenters
    class SemesterPresenter < Admin::Presenter
      serializer Admin::Serializers::SemesterSerializer

      link(:self) { |item, ctx| ctx.url("/admin/semesters/#{item.id}") }

      affordance :create,  scope: "semesters:create",  href: "/admin/semesters",     method: "POST"
      affordance :update,  scope: "semesters:update",  href: "/admin/semesters/:id", method: "PATCH"
      affordance :destroy, scope: "semesters:delete",  href: "/admin/semesters/:id", method: "DELETE"
    end
  end
end
