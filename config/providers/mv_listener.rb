# frozen_string_literal: true

Hanami.app.register_provider(:mv_listener) do
  prepare do
    require "api_geteway/mv/refresh_listener"
  end

  start do
    database_url = (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.database_url : ENV.fetch("DATABASE_URL"))
    logger       = target["logger"]

    listener = APIGeteway::Mv::RefreshListener.new(database_url:, logger:)

    thread = Thread.new { listener.run }
    thread.abort_on_exception = false
    thread.name = "mv_listener"

    register("mv_listener.thread",   thread)
    register("mv_listener.instance", listener)
  end

  stop do
    # Signal graceful stop; the loop exits within WAIT_SECS (30 s) + MV refresh time.
    # We join for 35 s to give it a full cycle before the process exits.
    target["mv_listener.instance"]&.stop!
    target["mv_listener.thread"]&.join(35)
  end
end
