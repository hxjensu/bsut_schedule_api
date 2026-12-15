# frozen_string_literal: true

module Admin
  module Presenters
    class KafedraPresenter < Admin::Presenter
      serializer Admin::Serializers::KafedraSerializer

      includes "faculty"

      # ── Per-item navigation links ────────────────────────────────────────
      link(:self)               { |k, ctx| ctx.url("/admin/kafedras/#{k.id}") }

      # Admin sub-resource collections
      link(:teachers)           { |k, ctx| ctx.url("/admin/kafedras/#{k.id}/teachers") }
      link(:curriculum_streams) { |k, ctx| ctx.url("/admin/kafedras/#{k.id}/curriculum_streams") }
      link(:schedule)           { |k, ctx| ctx.url("/admin/kafedras/#{k.id}/schedule") }
      link(:load)               { |k, ctx| ctx.url("/admin/kafedras/#{k.id}/load") }

      # Public portal — public teacher list and schedule for this kafedra
      link(:public_teachers)    { |k, ctx| ctx.url("/public/kafedras/#{k.id}/teachers") }
      link(:public_schedule)    { |k, ctx| ctx.url("/public/kafedras/#{k.id}/schedule") }

      # ── RBAC-gated affordances ───────────────────────────────────────────
      affordance :create,  scope: "kafedras:create",  href: "/admin/kafedras",     method: "POST"
      affordance :update,  scope: "kafedras:update",  href: "/admin/kafedras/:id", method: "PATCH"
      affordance :destroy, scope: "kafedras:delete",  href: "/admin/kafedras/:id", method: "DELETE"
    end
  end
end
