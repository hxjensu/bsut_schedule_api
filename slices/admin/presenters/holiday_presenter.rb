# frozen_string_literal: true

module Admin
  module Presenters
    class HolidayPresenter < Admin::Presenter
      serializer Admin::Serializers::HolidaySerializer

      link(:self) { |h, ctx| ctx.url("/admin/holidays/#{h.id}") }

      affordance :create,  scope: "holidays:create",
                 href: "/admin/holidays",     method: "POST"
      affordance :destroy, scope: "holidays:delete",
                 href: "/admin/holidays/:id", method: "DELETE"
    end
  end
end
