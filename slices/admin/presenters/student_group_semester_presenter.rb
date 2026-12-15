# frozen_string_literal: true

module Admin
  module Presenters
    class StudentGroupSemesterPresenter < Admin::Presenter
      serializer Admin::Serializers::StudentGroupSemesterSerializer

      includes "semester",
               "student_group",
               "student_group.speciality"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)               { |s, ctx| ctx.url("/admin/student_group_semesters/#{s.id}") }
      link(:curriculum_streams) { |s, ctx| ctx.url("/admin/student_group_semesters/#{s.id}/curriculum_streams") }
      link(:schedule)           { |s, ctx| ctx.url("/admin/student_group_semesters/#{s.id}/schedule") }
      link(:load)               { |s, ctx| ctx.url("/admin/student_group_semesters/#{s.id}/load") }
      link(:public_now)         { |s, ctx| ctx.url("/public/groups/#{s.id}/now") }
      link(:public_schedule)    { |s, ctx| ctx.url("/public/groups/#{s.id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :update,  scope: "student_group_semesters:update",
                 href: "/admin/student_group_semesters/:id", method: "PATCH"
      affordance :destroy, scope: "student_group_semesters:delete",
                 href: "/admin/student_group_semesters/:id", method: "DELETE"
      affordance :load_upload, scope: "student_group_semesters:create",
                 href: "/admin/student_group_semesters/:id/load", method: "POST"
    end
  end
end
