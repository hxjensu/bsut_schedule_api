# frozen_string_literal: true

module Admin
  module Presenters
    class TeacherTimeConstraintPresenter < Admin::Presenter
      serializer Admin::Serializers::TeacherTimeConstraintSerializer

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)    { |ttc, ctx| ctx.url("/admin/teacher_time_constraints/#{ttc.id}") }

      # Navigate to the teacher who owns this constraint
      link(:teacher) { |ttc, ctx| ctx.url("/admin/teachers/#{ttc.teacher_id}") }

      # Public portal — teacher schedule shows which slots are constrained
      link(:public_teacher_schedule) { |ttc, ctx| ctx.url("/public/teachers/#{ttc.teacher_id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "teacher_time_constraints:create",
                 href: "/admin/teacher_time_constraints",     method: "POST"
      affordance :destroy, scope: "teacher_time_constraints:delete",
                 href: "/admin/teacher_time_constraints/:id", method: "DELETE"
    end
  end
end
