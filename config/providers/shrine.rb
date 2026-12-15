Hanami.app.register_provider(:shrine) do
  prepare do
    require "shrine"
    require "shrine/storage/file_system"
    require "shrine/storage/s3"
    require "securerandom"
  end

  start do
    s3_options = {
      endpoint: (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery.minio_url : ENV.fetch("MINIO_ENDPOINT")),
      region: ENV.fetch("MINIO_REGION"),
      access_key_id: ENV.fetch("MINIO_ACCESS_KEY"),
      bucket: ENV.fetch("MINIO_BUCKET"),
      secret_access_key: ENV.fetch("MINIO_SECRET_KEY"),
      force_path_style: ENV.fetch("S3_FORCE_PATH_STYLE", "true") == "true"
    }

    Shrine.storages = {
      cache: Shrine::Storage::FileSystem.new("tmp/uploads/cache", prefix: "cache"), # temporary
      store: (ENV["DISCOVERY_ENABLED"] == "1" ? MilkDiscovery::Storage : Shrine::Storage::S3).new(**s3_options)
    }

    Shrine.plugin :entity
    Shrine.plugin :cached_attachment_data
    Shrine.plugin :restore_cached_data
    Shrine.plugin :form_assign
    Shrine.plugin :rack_file
    Shrine.plugin :validation_helpers
    Shrine.plugin :determine_mime_type

    register :shrine, Shrine
  end
end