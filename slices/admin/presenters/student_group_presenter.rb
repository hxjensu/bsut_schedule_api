# frozen_string_literal: true

module Admin
  module Presenters
    class StudentGroupPresenter < Admin::Presenter
      serializer Admin::Serializers::StudentGroupSerializer

      includes "speciality"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)      { |g, ctx| ctx.url("/admin/student_groups/#{g.id}") }

      # Admin: list of semesters this group participates in
      link(:semesters) { |g, ctx| ctx.url("/admin/student_groups/#{g.id}/semesters") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "student_groups:create",  href: "/admin/student_groups",     method: "POST"
      affordance :update,  scope: "student_groups:update",  href: "/admin/student_groups/:id", method: "PATCH"
      affordance :destroy, scope: "student_groups:delete",  href: "/admin/student_groups/:id", method: "DELETE"

      # Generate semester rows automatically for a group
      affordance :generate_semesters, scope: "student_groups:create",
                 href: "/admin/student_groups/:id/generate_semesters", method: "POST"
    end
  end
end
