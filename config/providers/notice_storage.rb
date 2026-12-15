# frozen_string_literal: true

# Generated notices are never served from a public bucket. The API writes to this
# storage and creates a short-lived signed URL only after authorizing each request.
Hanami.app.register_provider(:notice_storage) do
  prepare do
    require "shrine"
    require "shrine/storage/s3"
  end

  start do
    options = {
      region:            ENV.fetch("MINIO_REGION"),
      access_key_id:     ENV.fetch("MINIO_ACCESS_KEY"),
      secret_access_key: ENV.fetch("MINIO_SECRET_KEY"),
      force_path_style:  ENV.fetch("S3_FORCE_PATH_STYLE", "true") == "true",
      bucket:            ENV.fetch("NOTICE_EXPORT_BUCKET", "milk-schedule-notices")
    }

    register "notices.storage", (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery::Storage : Shrine::Storage::S3).new(**options.merge(endpoint: (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.minio_url : ENV.fetch("MINIO_ENDPOINT"))))
    # Uploads use the private Docker hostname. Browser downloads need the public
    # hostname, but remain private because every URL is short-lived and signed.
    register "notices.url_storage", Shrine::Storage::S3.new(**options.merge(
      endpoint: ENV.fetch("NOTICE_EXPORT_PUBLIC_ENDPOINT", (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.minio_url : ENV.fetch("MINIO_ENDPOINT")))
    ))
  end
end
