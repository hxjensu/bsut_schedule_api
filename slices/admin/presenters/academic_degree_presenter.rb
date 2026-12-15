# frozen_string_literal: true

module Admin
  module Presenters
    class AcademicDegreePresenter < Admin::Presenter
      serializer Admin::Serializers::AcademicDegreeSerializer

      link(:self) { |item, ctx| ctx.url("/admin/academic_degrees/#{item.id}") }

      affordance :create,  scope: "academic_degrees:create",  href: "/admin/academic_degrees",     method: "POST"
      affordance :update,  scope: "academic_degrees:update",  href: "/admin/academic_degrees/:id", method: "PATCH"
      affordance :destroy, scope: "academic_degrees:delete",  href: "/admin/academic_degrees/:id", method: "DELETE"
    end
  end
end
