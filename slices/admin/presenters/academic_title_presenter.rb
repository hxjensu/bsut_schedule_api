# frozen_string_literal: true

module Admin
  module Presenters
    class AcademicTitlePresenter < Admin::Presenter
      serializer Admin::Serializers::AcademicTitleSerializer

      link(:self) { |item, ctx| ctx.url("/admin/academic_titles/#{item.id}") }

      affordance :create,  scope: "academic_titles:create",  href: "/admin/academic_titles",     method: "POST"
      affordance :update,  scope: "academic_titles:update",  href: "/admin/academic_titles/:id", method: "PATCH"
      affordance :destroy, scope: "academic_titles:delete",  href: "/admin/academic_titles/:id", method: "DELETE"
    end
  end
end
