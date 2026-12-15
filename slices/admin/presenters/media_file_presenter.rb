# frozen_string_literal: true

module Admin
  module Presenters
    class MediaFilePresenter < Admin::Presenter
      serializer Admin::Serializers::MediaFileSerializer
      includes   # no associations to combine

      link(:self)   { |f, ctx| ctx.url("/admin/media_files/#{f.id}") }
      link(:url)    { |f, ctx| f.clean? ? ctx.url("/admin/media_files/#{f.id}/url") : nil }
      link(:events) { |_f, ctx| ctx.url("/admin/stream") }

      affordance :destroy, scope: "media_files:delete",
                           href: "/admin/media_files/:id", method: "DELETE"
    end
  end
end
