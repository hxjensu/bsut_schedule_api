# frozen_string_literal: true

module Admin
  module Presenters
    class PostPresenter < Admin::Presenter
      serializer Admin::Serializers::PostSerializer

      link(:self) { |item, ctx| ctx.url("/admin/posts/#{item.id}") }

      affordance :create,  scope: "posts:create",  href: "/admin/posts",     method: "POST"
      affordance :update,  scope: "posts:update",  href: "/admin/posts/:id", method: "PATCH"
      affordance :destroy, scope: "posts:delete",  href: "/admin/posts/:id", method: "DELETE"
    end
  end
end
