# frozen_string_literal: true

Hanami.app.register_provider(:observability) do
  prepare do
    require "api_geteway/observability/whois_resolver"
    require "api_geteway/observability/async_sink"
  end

  start do
    whois_resolver = if ENV.fetch("WHOIS_ENABLED", "true") == "true"
      APIGeteway::Observability::WhoisResolver.new(
        cache_size: 512,
        ttl:        ENV.fetch("WHOIS_CACHE_TTL", "3600").to_i
      )
    end

    sink = APIGeteway::Observability::AsyncSink.new(
      path:           ENV.fetch("ACCESS_LOG_PATH", "log/access.json"),
      queue_size:     ENV.fetch("ACCESS_LOG_QUEUE_SIZE", "4096").to_i,
      whois_resolver: whois_resolver
    )

    register :observability_sink, sink

    at_exit { sink.shutdown }
  end
end
