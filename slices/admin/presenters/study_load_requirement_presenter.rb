# frozen_string_literal: true

module Admin
  module Presenters
    class StudyLoadRequirementPresenter < Admin::Presenter
      serializer Admin::Serializers::StudyLoadRequirementSerializer

      includes "activity_type", "curriculum_stream", "curriculum_stream.subject", "curriculum_stream.kafedra"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)              { |r, ctx| ctx.url("/admin/study_load_requirements/#{r.id}") }

      # Navigate up to the curriculum stream this requirement belongs to
      link(:curriculum_stream) { |r, ctx| ctx.url("/admin/curriculum_streams/#{r.stream_id}") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "study_load_requirements:create",  href: "/admin/study_load_requirements",     method: "POST"
      affordance :update,  scope: "study_load_requirements:update",  href: "/admin/study_load_requirements/:id", method: "PATCH"
      affordance :destroy, scope: "study_load_requirements:delete",  href: "/admin/study_load_requirements/:id", method: "DELETE"
    end
  end
end
