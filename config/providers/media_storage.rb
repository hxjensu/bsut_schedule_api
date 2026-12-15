# frozen_string_literal: true

Hanami.app.register_provider(:media_storage) do
  prepare do
    require "shrine"
    require "shrine/storage/s3"
    require "shrine/storage/file_system"
    require "api_geteway/media/uploader"
    require "api_geteway/media/sanitization_error"
  end

  start do
    s3_base = {
      endpoint:          (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.minio_url : ENV.fetch("MINIO_ENDPOINT")),
      region:            ENV.fetch("MINIO_REGION"),
      access_key_id:     ENV.fetch("MINIO_ACCESS_KEY"),
      secret_access_key: ENV.fetch("MINIO_SECRET_KEY"),
      force_path_style:  ENV.fetch("S3_FORCE_PATH_STYLE", "true") == "true"
    }

    quarantine_storage = (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery::Storage : Shrine::Storage::S3).new(
      **s3_base,
      bucket: ENV.fetch("MEDIA_QUARANTINE_BUCKET", "media-quarantine")
    )

    clean_storage = (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery::Storage : Shrine::Storage::S3).new(
      **s3_base,
      bucket: ENV.fetch("MEDIA_CLEAN_BUCKET", "media-clean")
    )

    MediaUploader.storages = {
      cache:      Shrine::Storage::FileSystem.new("tmp/uploads/media_cache"),
      quarantine: quarantine_storage,
      clean:      clean_storage
    }

    register "media.uploader",    MediaUploader
    register "media.quarantine",  quarantine_storage
    register "media.clean",       clean_storage
  end
end
