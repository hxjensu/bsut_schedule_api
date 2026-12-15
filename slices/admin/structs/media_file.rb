# frozen_string_literal: true

module Admin
  module Structs
    class MediaFile < Admin::DB::Struct
      IMAGE_MIME        = %w[image/jpeg image/png image/gif image/webp image/heic image/avif].freeze
      DOC_MIME          = %w[application/vnd.openxmlformats-officedocument.wordprocessingml.document application/msword].freeze
      SPREADSHEET_MIME  = %w[application/vnd.openxmlformats-officedocument.spreadsheetml.sheet application/vnd.ms-excel].freeze

      def quarantined? = status == "quarantined"
      def scanning?    = status == "scanning"
      def clean?       = status == "clean"
      def rejected?    = status == "rejected"

      def image?       = IMAGE_MIME.include?(detected_mime.to_s)
      def pdf?         = detected_mime == "application/pdf"
      def document?    = DOC_MIME.include?(detected_mime.to_s)
      def spreadsheet? = SPREADSHEET_MIME.include?(detected_mime.to_s)

      # True when the file has been sanitized and is safe to serve.
      def servable? = clean?

      # Human-readable file size, e.g. "2.4 MB".
      def formatted_size
        return "unknown" if file_size.nil?

        bytes = file_size.to_f
        return "#{bytes.round} B" if bytes < 1024
        return "#{(bytes / 1024).round(1)} KB" if bytes < 1024**2

        "#{(bytes / 1024**2).round(1)} MB"
      end
    end
  end
end
