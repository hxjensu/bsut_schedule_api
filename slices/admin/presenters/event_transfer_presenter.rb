# frozen_string_literal: true

module Admin
  module Presenters
    class EventTransferPresenter < Admin::Presenter
      serializer Admin::Serializers::EventTransferSerializer

      link(:self)           { |t, ctx| ctx.url("/admin/event_transfers/#{t.id}") }
      link(:schedule_event) { |t, ctx| ctx.url("/admin/schedule_events/#{t.schedule_event_id}") }

      affordance :create,  scope: "event_transfers:create",
                 href: "/admin/schedule_events/:schedule_event_id/transfers", method: "POST"
      affordance :destroy, scope: "event_transfers:delete",
                 href: "/admin/event_transfers/:id",                          method: "DELETE"
    end
  end
end
