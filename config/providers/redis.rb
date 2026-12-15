# frozen_string_literal: true

Hanami.app.register_provider(:redis) do
  prepare do
    require "redis"
    require "connection_pool"
  end

  start do
    # A single unpooled Redis client serialized every Puma thread through one socket — a
    # slow/hung Redis call would stall the whole process instead of just exhausting a
    # bounded pool (security review 2026-07-12 §4.3). ConnectionPool::Wrapper proxies
    # method calls transparently, so every existing call site (`redis.get`, `.setex`,
    # `.publish`, ...) keeps working unchanged. Pool size must be >= Puma's per-process
    # thread count, same reasoning as the DB pool (config/database.yaml).
    pool_size = Integer(ENV.fetch("REDIS_POOL_SIZE") { ENV.fetch("HANAMI_MAX_THREADS", 5).to_i + 2 })
    timeout   = Integer(ENV.fetch("REDIS_POOL_TIMEOUT", 5))

    redis = ConnectionPool::Wrapper.new(size: pool_size, timeout: timeout) do
      (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery::RedisClient.new : Redis.new(url: target["settings"].redis_url, timeout: timeout))
    end

    register :redis, redis
  end
end
