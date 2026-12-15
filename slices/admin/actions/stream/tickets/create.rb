# frozen_string_literal: true

module Admin
  module Actions
    module Stream
      module Tickets
        # POST /admin/stream/ticket
        #
        # Mints a short-lived, single-use ticket for GET /admin/stream. EventSource can't
        # set an Authorization header, so instead of putting the long-lived access JWT in
        # that endpoint's query string, the client exchanges its normal Bearer token here
        # first, then opens the stream with `?ticket=`. Going through the full Admin::Action
        # pipeline to mint the ticket also means an account stuck on must_change_password
        # can no longer reach the stream (previously bypassed — security review §3.7).
        class Create < Admin::Action
          authorize_as resource: "stream", action: :read

          include Deps[ticket_store: "auth.stream_ticket_store"]

          def handle(_request, response)
            ticket = ticket_store.issue(role: current_account.role)

            response.status = 201
            response.body = {
              data: {
                type: "stream_ticket",
                attributes: { ticket: ticket, expires_in: ticket_store.ttl }
              }
            }.to_json
          end
        end
      end
    end
  end
end
