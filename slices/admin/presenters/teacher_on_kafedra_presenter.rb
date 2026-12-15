# frozen_string_literal: true

module Admin
  module Presenters
    class TeacherOnKafedraPresenter < Admin::Presenter
      serializer Admin::Serializers::TeacherOnKafedraSerializer

      includes "teacher", "kafedra"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)    { |tok, ctx| ctx.url("/admin/teacher_on_kafedras/#{tok.id}") }

      # Navigate to each side of the junction
      link(:teacher) { |tok, ctx| ctx.url("/admin/teachers/#{tok.teacher_id}") }
      link(:kafedra) { |tok, ctx| ctx.url("/admin/kafedras/#{tok.kafedra_id}") }

      # Public portal — teacher's schedule is publicly accessible
      link(:public_teacher_schedule) { |tok, ctx| ctx.url("/public/teachers/#{tok.teacher_id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "teacher_on_kafedras:create",  href: "/admin/teacher_on_kafedras",     method: "POST"
      affordance :update,  scope: "teacher_on_kafedras:update",  href: "/admin/teacher_on_kafedras/:id", method: "PATCH"
      affordance :destroy, scope: "teacher_on_kafedras:delete",  href: "/admin/teacher_on_kafedras/:id", method: "DELETE"
    end
  end
end
