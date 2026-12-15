# frozen_string_literal: true

require "redis"
require "connection_pool"

module APIGeteway
  # Redis-backed cache store for Rack::Attack throttle counters.
  #
  # Phase-1 was an in-process Mutex+Hash that was NOT shared across Puma workers
  # (each worker had its own counter, effectively multiplying all rate limits by
  # the worker count).  This implementation stores counters in Redis, giving a
  # single shared view across every Puma worker and every Puma process.
  #
  # The Redis connection is established lazily on first use so this object can
  # be constructed safely during `config/app.rb` class-load time (before the
  # `:redis` provider starts). It's pooled (rather than one client shared by every
  # thread) for the same reason as the app's main Redis connection — Rack::Attack
  # runs on literally every request, so a hung Redis call here would stall the whole
  # process (security review 2026-07-12 §4.3).
  #
  # Fiber-scheduler note (Phase 5 audit):
  #   redis-rb 5.x uses a synchronous blocking socket.  Under Puma threads this
  #   is safe.  If the app migrates to Falcon (fiber-per-request), these calls
  #   MUST be replaced with async-redis to avoid blocking the fiber reactor.
  #   The swap point is the `#redis` accessor below.
  class RackAttackStore
    PREFIX = "rack_attack:"

    # INCRBY + conditional EXPIRE in one server-side round trip, so a process
    # crash between the two can never leave a counter that increments forever
    # without a TTL (which would permanently throttle the IP/email).
    INCREMENT_AND_EXPIRE = <<~LUA.freeze
      local count = redis.call('INCRBY', KEYS[1], ARGV[1])
      if count == tonumber(ARGV[1]) and tonumber(ARGV[2]) > 0 then
        redis.call('EXPIRE', KEYS[1], ARGV[2])
      end
      return count
    LUA

    def initialize(redis_url: ENV.fetch("REDIS_URL", nil))
      @redis_url = redis_url
    end

    # Rack::Attack calls increment for every throttled request.
    # The conditional EXPIRE (only when count == amount, i.e. first increment in
    # this window) matches the sliding-counter semantics Rack::Attack expects.
    def increment(key, amount = 1, options = {})
      k = prefixed(key)
      redis.eval(INCREMENT_AND_EXPIRE, keys: [k], argv: [amount, options[:expires_in].to_i])
    end

    def read(key)
      v = redis.get(prefixed(key))
      v ? Integer(v) : nil
    end

    def write(key, value, options = {})
      k = prefixed(key)
      if (ttl = options[:expires_in])
        redis.setex(k, ttl.to_i, value.to_s)
      else
        redis.set(k, value.to_s)
      end
    end

    def delete(key)
      redis.del(prefixed(key))
    end

    private

    def prefixed(key) = "#{PREFIX}#{key}"

    def redis
      return (@discovery_redis ||= MilkDiscovery::RedisClient.new) if ENV["DISCOVERY_ENABLED"] == "1"
      @redis ||= ConnectionPool::Wrapper.new(size: pool_size, timeout: pool_timeout) do
        Redis.new(url: @redis_url, timeout: pool_timeout)
      end
    end

    def pool_size
      Integer(ENV.fetch("REDIS_POOL_SIZE") { ENV.fetch("HANAMI_MAX_THREADS", 5).to_i + 2 })
    end

    def pool_timeout
      Integer(ENV.fetch("REDIS_POOL_TIMEOUT", 5))
    end
  end
end
