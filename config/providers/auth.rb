# frozen_string_literal: true

# Wires the shared authentication services from settings + the redis provider, and exposes
# them under dotted keys so any slice can `include Deps["auth.token_codec"]`.
Hanami.app.register_provider(:auth) do
  start do
    target.start(:redis)
    settings = target["settings"]

    register "auth.token_codec", APIGeteway::Auth::TokenCodec.new(
      secret: settings.jwt_secret,
      ttl: settings.access_token_ttl
    )

    register "auth.refresh_store", APIGeteway::Auth::RefreshStore.new(
      redis: target["redis"],
      ttl: settings.refresh_token_ttl
    )

    register "auth.stream_ticket_store", APIGeteway::Auth::StreamTicketStore.new(
      redis: target["redis"],
      ttl: settings.stream_ticket_ttl
    )
  end
end
