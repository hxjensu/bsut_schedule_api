# frozen_string_literal: true

module Admin
  module Presenters
    class SpecialityPresenter < Admin::Presenter
      serializer Admin::Serializers::SpecialitySerializer

      includes "faculty"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)           { |s, ctx| ctx.url("/admin/specialities/#{s.id}") }

      # Admin: student groups that belong to this speciality
      link(:student_groups) { |s, ctx| ctx.url("/admin/specialities/#{s.id}/student_groups") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "specialities:create",  href: "/admin/specialities",     method: "POST"
      affordance :update,  scope: "specialities:update",  href: "/admin/specialities/:id", method: "PATCH"
      affordance :destroy, scope: "specialities:delete",  href: "/admin/specialities/:id", method: "DELETE"
    end
  end
end
