# frozen_string_literal: true

require "cgi"

module APIGeteway
  module Media
    # Generates short-lived presigned S3 (MinIO) URLs so no object key or
    # bucket name is ever exposed to clients in a raw form.
    #
    # Clients receive a URL that expires after EXPIRY_SECONDS and carries a
    # content-disposition header, forcing the browser to download rather than
    # render.  The URL is opaque — it reveals nothing about the bucket layout.
    #
    # Usage:
    #   service = PresignedUrlService.new(excel_storage: Shrine.storages[:store],
    #                                     clean_storage: MediaUploader.storages[:clean],
    #                                     notice_storage: notice_storage)
    #   url = service.excel_url(storage_id, filename: "schedule.xlsx")
    #   url = service.media_url(clean_storage_id, filename: "photo.jpg")
    class PresignedUrlService
      EXPIRY_SECONDS = 900  # 15 minutes
      NOTICE_EXPIRY_SECONDS = 300 # 5 minutes; printable notices contain staff schedules.

      def initialize(excel_storage:, clean_storage:, notice_storage:)
        @excel_storage = excel_storage
        @clean_storage = clean_storage
        @notice_storage = notice_storage
      end

      def excel_url(storage_id, filename: nil)
        presign(@excel_storage, storage_id, filename: filename)
      end

      def media_url(clean_storage_id, filename: nil)
        presign(@clean_storage, clean_storage_id, filename: filename)
      end

      def notice_url(storage_id, filename:)
        presign(@notice_storage, storage_id, filename: filename, expires_in: NOTICE_EXPIRY_SECONDS)
      end

      private

      def presign(storage, key, filename: nil, expires_in: EXPIRY_SECONDS)
        opts = { expires_in: expires_in }
        if filename
          safe = CGI.escape(filename.encode("UTF-8", invalid: :replace, undef: :replace))
          opts[:response_content_disposition] = "attachment; filename*=UTF-8''#{safe}"
        end
        storage.url(key, **opts)
      end
    end
  end
end
