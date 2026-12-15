# frozen_string_literal: true

require "ipaddr"

module APIGeteway
  module Observability
    # Resolves the real client IP from a Rack env, walking X-Forwarded-For /
    # X-Real-Ip from the right and skipping trusted proxy hops. Shared by
    # AccessLogger and the admin audit trail so both agree on the same IP.
    class ClientIp
      TRUSTED_PROXY_HEADERS = %w[HTTP_X_FORWARDED_FOR HTTP_X_REAL_IP].freeze

      ENV_TRUSTED_PROXIES = ENV.fetch("TRUSTED_PROXIES", "").split(",").map(&:strip).reject(&:empty?).freeze

      def self.resolve(env, trusted_proxies: ENV_TRUSTED_PROXIES)
        new(trusted_proxies).resolve(env)
      end

      def initialize(trusted_proxies = [])
        @trusted_proxies = Array(trusted_proxies).filter_map { |p| IPAddr.new(p) rescue nil }
      end

      def resolve(env)
        TRUSTED_PROXY_HEADERS.each do |header|
          value = env[header]
          next unless value

          ips = value.split(",").map(&:strip)
          # Walk from right, skip trusted proxies, return first non-trusted.
          ip = ips.reverse.find { |i| !trusted_proxy?(i) }
          return ip if ip
        end
        env["REMOTE_ADDR"]
      end

      private

      def trusted_proxy?(ip_str)
        addr = IPAddr.new(ip_str) rescue nil
        return false unless addr

        @trusted_proxies.any? { |p| p.include?(addr) }
      end
    end
  end
end
