# frozen_string_literal: true

module Admin
  module Presenters
    class WeekdayTransferPresenter < Admin::Presenter
      serializer Admin::Serializers::WeekdayTransferSerializer

      link(:self) { |t, ctx| ctx.url("/admin/weekday_transfers/#{t.id}") }

      affordance :create,  scope: "weekday_transfers:create",
                 href: "/admin/weekday_transfers",     method: "POST"
      affordance :destroy, scope: "weekday_transfers:delete",
                 href: "/admin/weekday_transfers/:id", method: "DELETE"
    end
  end
end
