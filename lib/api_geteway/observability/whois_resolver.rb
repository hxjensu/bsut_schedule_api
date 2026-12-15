# frozen_string_literal: true

require "ipaddr"
require "socket"
require "timeout"

module APIGeteway
  module Observability
    # Resolves whois-style info for a given IP.
    # Called ONLY from the async writer thread — never the request thread.
    # Uses a simple LRU+TTL cache keyed on the /24 (IPv4) or /48 (IPv6) prefix.
    class WhoisResolver
      PRIVATE_RANGES = [
        IPAddr.new("10.0.0.0/8"),
        IPAddr.new("172.16.0.0/12"),
        IPAddr.new("192.168.0.0/16"),
        IPAddr.new("127.0.0.0/8"),
        IPAddr.new("::1/128"),
        IPAddr.new("fc00::/7"),
      ].freeze

      WHOIS_HOST    = "whois.iana.org"
      WHOIS_PORT    = 43
      QUERY_TIMEOUT = 5   # seconds

      def initialize(cache_size: 512, ttl: 3600)
        @cache    = {}          # { cache_key => { result:, expires_at: } }
        @lru      = []          # ordered list of cache keys (oldest first)
        @max_size = cache_size
        @ttl      = ttl
      end

      # Returns a hash or nil. Thread-safe (called from single writer thread only).
      def lookup(ip_str)
        return nil if private?(ip_str)

        key = cache_key(ip_str)
        cached = @cache[key]
        return cached[:result] if cached && cached[:expires_at] > Time.now

        result = fetch_whois(ip_str)
        store(key, result)
        result
      rescue StandardError
        nil
      end

      private

      def private?(ip_str)
        addr = IPAddr.new(ip_str)
        PRIVATE_RANGES.any? { |range| range.include?(addr) }
      rescue IPAddr::InvalidAddressError
        true
      end

      def cache_key(ip_str)
        addr = IPAddr.new(ip_str)
        addr.ipv4? ? addr.mask(24).to_s : addr.mask(48).to_s
      rescue IPAddr::InvalidAddressError
        ip_str
      end

      # Minimal whois query — returns hash with :org key or nil.
      def fetch_whois(ip_str)
        response = Timeout.timeout(QUERY_TIMEOUT) do
          sock = TCPSocket.new(WHOIS_HOST, WHOIS_PORT)
          sock.puts("#{ip_str}\r\n")
          data = sock.read
          sock.close
          data
        end
        parse_whois(response)
      rescue StandardError
        nil
      end

      def parse_whois(text)
        return nil unless text

        org  = text[/^OrgName:\s*(.+)/i, 1]&.strip
        net  = text[/^NetName:\s*(.+)/i, 1]&.strip
        ctry = text[/^Country:\s*(.+)/i, 1]&.strip
        { org: org, net: net, country: ctry }.compact
      end

      def store(key, result)
        @cache.delete(key)
        @lru.delete(key)

        if @lru.size >= @max_size
          oldest = @lru.shift
          @cache.delete(oldest)
        end

        @cache[key] = { result: result, expires_at: Time.now + @ttl }
        @lru.push(key)
      end
    end
  end
end
