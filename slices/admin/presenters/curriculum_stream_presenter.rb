# frozen_string_literal: true

module Admin
  module Presenters
    class CurriculumStreamPresenter < Admin::Presenter
      serializer Admin::Serializers::CurriculumStreamSerializer

      # Single source of truth for the association graph shared between
      # the repo's aggregate combine and the serializer include: option.
      includes "kafedra",
               "subject",
               "study_load_requirements",
               "study_load_requirements.activity_type",
               "student_group_semester",
               "student_group_semester.semester",
               "student_group_semester.student_group",
               "student_group_semester.student_group.speciality"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)           { |cs, ctx| ctx.url("/admin/curriculum_streams/#{cs.id}") }
      link(:group_semester) { |cs, ctx| ctx.url("/admin/student_group_semesters/#{cs.group_semester_id}") }
      link(:kafedra)        { |cs, ctx| ctx.url("/admin/kafedras/#{cs.kafedra_id}") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "curriculum_streams:create",  href: "/admin/curriculum_streams",     method: "POST"
      affordance :update,  scope: "curriculum_streams:update",  href: "/admin/curriculum_streams/:id", method: "PATCH"
      affordance :destroy, scope: "curriculum_streams:delete",  href: "/admin/curriculum_streams/:id", method: "DELETE"
    end
  end
end
