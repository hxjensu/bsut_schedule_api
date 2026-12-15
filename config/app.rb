# frozen_string_literal: true

require_relative "../lib/api_geteway/secret_env"
APIGeteway::SecretEnv.load!

require "milk_discovery_boot" if ENV["DISCOVERY_ENABLED"] == "1"
require "hanami"
require "rack/cors"
require "rack/attack"
require "api_geteway/rack_attack_store"
require "api_geteway/observability/error_logger"
require "api_geteway/observability/access_logger"

module APIGeteway
  class App < Hanami::App
    config.shared_app_component_keys += [
      "shrine", "redis", "auth.token_codec", "auth.refresh_store", "auth.stream_ticket_store",
      "background.dispatcher",
      "media.uploader", "media.quarantine", "media.clean",
      "media.presigned_url_service", "notices.storage", "notices.url_storage"
    ]

    # The AccessLogger/audit sinks are already confirmed JSON; this closes the gap on
    # the general (exception / non-audit-failure) application logger, which otherwise
    # had no confirmed structured-log guarantee in production — plain-text log lines
    # are much harder to alert on at scale (security review 2026-07-12 §5c).
    config.logger.formatter = :json if ENV.fetch("HANAMI_ENV", "development") == "production"
    # ORM SQL logging interpolates bind values, which can include teacher data,
    # wish text, and callback capability digests. Keep routine SQL out of the
    # general log; request metadata and audit events have dedicated sinks.
    config.logger.level = :warn

    config.middleware.use APIGeteway::Observability::ErrorLogger

    config.middleware.use Rack::Cors do
      allow do
        origins(*ENV.fetch("CORS_ORIGINS", "http://localhost:3000").split(",").map(&:strip))
        resource "*",
          headers: :any,
          methods: %i[get post patch put delete options head],
          credentials: false,
          max_age: 86_400
      end
    end

    Rack::Attack.cache.store = APIGeteway::RackAttackStore.new

    # Rate limiting
    Rack::Attack.throttle("login/ip", limit: 10, period: 60) do |req|
      req.ip if req.path == "/auth/sessions" && req.post?
    end

    Rack::Attack.throttle("login/email", limit: 5, period: 300) do |req|
      if req.path == "/auth/sessions" && req.post?
        body = req.env["rack.input"].read
        req.env["rack.input"].rewind
        parsed = JSON.parse(body) rescue {}
        parsed["email"]&.downcase&.strip
      end
    end

    Rack::Attack.throttle("refresh/ip", limit: 20, period: 60) do |req|
      req.ip if req.path == "/auth/sessions/refresh" && req.post?
    end

    # Throttle password-change attempts to prevent brute-forcing current_password.
    Rack::Attack.throttle("password_change/ip", limit: 5, period: 300) do |req|
      req.ip if req.path == "/auth/password" && req.post?
    end

    # Public portal — general IP throttle
    Rack::Attack.throttle("public/by_ip", limit: 60, period: 60) do |req|
      req.ip if req.path.start_with?("/public/")
    end

    # Public portal — tighter throttle for CPU-heavy trigram search
    Rack::Attack.throttle("public/search/by_ip", limit: 20, period: 60) do |req|
      req.ip if req.path.start_with?("/public/teachers") && req.params["q"]
    end

    # Schedule recommendations recompute viable placements for every requirement of a
    # group per call — real DB/compute cost per request, available to any authenticated
    # non-privileged account.
    Rack::Attack.throttle("admin/schedule_recommendations/by_ip", limit: 30, period: 60) do |req|
      req.ip if req.path == "/admin/schedule_recommendations" && req.post?
    end

    # Uploads are disk/MinIO/virus-scan bound — throttle independently of the general
    # write-endpoint traffic.
    Rack::Attack.throttle("admin/uploads/by_ip", limit: 20, period: 60) do |req|
      req.ip if req.path.start_with?("/admin/uploads/") && req.post?
    end

    Rack::Attack.throttled_responder = lambda do |_req|
      [429, { "content-type" => "application/vnd.api+json" }, [{ error: "too many requests" }.to_json]]
    end

    config.middleware.use Rack::Attack
    config.middleware.use APIGeteway::Observability::AccessLogger,
      trusted_proxies: ENV.fetch("TRUSTED_PROXIES", "").split(",").map(&:strip).reject(&:empty?)
    config.middleware.use :body_parser, :json
  end
end
