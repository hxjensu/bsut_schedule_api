# frozen_string_literal: true

Hanami.app.register_provider(:presigned_url) do
  prepare do
    require "api_geteway/media/presigned_url_service"
  end

  start do
    target.start(:shrine)
    target.start(:media_storage)
    target.start(:notice_storage)

    register "media.presigned_url_service", APIGeteway::Media::PresignedUrlService.new(
      excel_storage: Shrine.storages[:store],
      clean_storage: MediaUploader.storages[:clean],
      notice_storage: target["notices.url_storage"]
    )
  end
end
