# frozen_string_literal: true

require "shrine"
require "shrine/storage/s3"
require "shrine/storage/file_system"
require "marcel"

# Dedicated Shrine uploader for user-supplied media files (images, PDF, DOCX).
#
# Storage layout (configured by media_storage provider):
#   :cache      → local filesystem tmp cache (multipart receive)
#   :quarantine → MinIO MEDIA_QUARANTINE_BUCKET (files land here on upload)
#   :clean      → MinIO MEDIA_CLEAN_BUCKET   (promoted here after sanitization passes)
#
# Validation uses magic-byte detection (`:marcel` analyzer), not the
# client-declared Content-Type, so renamed executables are caught immediately.
class MediaUploader < Shrine
  ALLOWED_MIME = %w[
    image/jpeg
    image/png
    image/gif
    image/webp
    image/heic
    image/avif
    application/pdf
    application/vnd.openxmlformats-officedocument.wordprocessingml.document
    application/msword
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
    application/vnd.ms-excel
  ].freeze

  MAX_SIZE = ENV.fetch("MEDIA_MAX_FILE_SIZE", "52428800").to_i  # default 50 MB

  plugin :validation_helpers
  plugin :determine_mime_type, analyzer: :marcel
  plugin :rack_file

  Attacher.validate do
    validate_mime_type MediaUploader::ALLOWED_MIME,
                       message: "unsupported file type — only images, PDF, DOCX/DOC, XLS/XLSX allowed"
    validate_max_size  MediaUploader::MAX_SIZE,
                       message: "file too large (max #{MediaUploader::MAX_SIZE / (1024 * 1024)} MB)"
  end
end
