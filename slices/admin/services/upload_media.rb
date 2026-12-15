# frozen_string_literal: true

require "marcel"

module Admin
  module Services
    # Receives a rack file param, validates the file type via magic bytes,
    # stores it to the quarantine MinIO bucket, creates a `media_files` record,
    # and asynchronously dispatches the sanitization pipeline.
    #
    # The HTTP response (201) is returned immediately after the file lands in
    # quarantine; the actual sanitization runs in a background thread.
    # Clients must poll `GET /admin/media_files/:id` (or listen to a webhook)
    # to learn when `status` transitions to "clean" or "rejected".
    class UploadMedia < APIGeteway::Service
      include Deps[
        dispatcher:      "background.dispatcher",
        media_files:     "repos.media_file_repo",
        media_uploader:  "media.uploader",
        sanitize:        "services.sanitize_media_file"
      ]

      def call(file_param:, account_id: nil)
        detected_mime = detect_mime(file_param)

        unless MediaUploader::ALLOWED_MIME.include?(detected_mime)
          throw_failure Failure([:validation_error,
                                 ["unsupported file type '#{detected_mime}' — allowed: #{MediaUploader::ALLOWED_MIME.join(', ')}"]])
        end

        file_size = file_param[:tempfile].size
        if file_size > MediaUploader::MAX_SIZE
          throw_failure Failure([:validation_error,
                                 ["file too large (#{file_size} B) — max #{MediaUploader::MAX_SIZE} B"]])
        end

        file_param[:tempfile].rewind
        uploaded = media_uploader.new(:quarantine).upload(
          file_param[:tempfile],
          metadata: {
            "filename"  => file_param[:filename],
            "mime_type" => detected_mime,
            "size"      => file_size
          }
        )

        record = media_files.create(
          title:                  file_param[:filename],
          storage_id:             uploaded.id,
          original_mime:          file_param[:type].to_s,
          detected_mime:          detected_mime,
          file_size:              file_size,
          status:                 "quarantined",
          uploaded_by_account_id: account_id,
          metadata:               uploaded.metadata.to_json
        )

        fid = record.id
        dispatcher.dispatch { sanitize.call(fid) }

        record.id
      end

      private

      def detect_mime(file_param)
        file_param[:tempfile].rewind
        Marcel::MimeType.for(
          file_param[:tempfile],
          name:         file_param[:filename],
          declared_type: file_param[:type]
        )
      ensure
        file_param[:tempfile]&.rewind
      end
    end
  end
end
