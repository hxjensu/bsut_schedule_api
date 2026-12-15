# frozen_string_literal: true

module Admin
  module Presenters
    class TeacherPresenter < Admin::Presenter
      serializer Admin::Serializers::TeacherSerializer

      # Single source of truth for the association graph — both the repo's
      # `aggregate` combine and the jsonapi-serializer `include:` option
      # read this list so the two never drift apart.
      includes "post", "academic_degree", "academic_title",
               "teacher_on_kafedras", "teacher_on_kafedras.kafedra"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)            { |t, ctx| ctx.url("/admin/teachers/#{t.id}") }

      # Admin: teaching load and schedule for this teacher
      link(:load)            { |t, ctx| ctx.url("/admin/teachers/#{t.id}/load") }
      link(:schedule)        { |t, ctx| ctx.url("/admin/teachers/#{t.id}/schedule") }

      # Public portal — any client can view the teacher's public schedule
      link(:public_schedule) { |t, ctx| ctx.url("/public/teachers/#{t.id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "teachers:create",  href: "/admin/teachers",     method: "POST"
      affordance :update,  scope: "teachers:update",  href: "/admin/teachers/:id", method: "PATCH"
      affordance :destroy, scope: "teachers:delete",  href: "/admin/teachers/:id", method: "DELETE"
    end
  end
end
