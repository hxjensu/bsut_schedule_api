# frozen_string_literal: true

module Admin
  module Presenters
    class ExcelFilePresenter < Admin::Presenter
      serializer Admin::Serializers::ExcelFileSerializer
      includes # no associations to combine

      link(:self) { |f, ctx| ctx.url("/admin/files/#{f.id}") }
      link(:url)  { |f, ctx| ctx.url("/admin/files/#{f.id}/url") }

      affordance :destroy, scope: "uploads:delete", href: "/admin/files/:id", method: "DELETE"
    end
  end
end
