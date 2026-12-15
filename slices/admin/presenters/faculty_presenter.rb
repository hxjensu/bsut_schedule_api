# frozen_string_literal: true

module Admin
  module Presenters
    class FacultyPresenter < Admin::Presenter
      serializer Admin::Serializers::FacultySerializer

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)          { |f, ctx| ctx.url("/admin/faculties/#{f.id}") }

      # Admin sub-resource collections
      link(:kafedras)      { |f, ctx| ctx.url("/admin/faculties/#{f.id}/kafedras") }
      link(:specialities)  { |f, ctx| ctx.url("/admin/faculties/#{f.id}/specialities") }
      link(:teachers)      { |f, ctx| ctx.url("/admin/faculties/#{f.id}/teachers") }
      link(:groups)        { |f, ctx| ctx.url("/admin/faculties/#{f.id}/groups") }
      link(:schedule)      { |f, ctx| ctx.url("/admin/faculties/#{f.id}/schedule") }
      link(:load)          { |f, ctx| ctx.url("/admin/faculties/#{f.id}/load") }

      # Public portal — groups visible to end-users without auth
      link(:public_groups) { |f, ctx| ctx.url("/public/faculties/#{f.id}/groups") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "faculties:create",  href: "/admin/faculties",     method: "POST"
      affordance :update,  scope: "faculties:update",  href: "/admin/faculties/:id", method: "PATCH"
      affordance :destroy, scope: "faculties:delete",  href: "/admin/faculties/:id", method: "DELETE"
    end
  end
end
