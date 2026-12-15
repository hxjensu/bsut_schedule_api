# frozen_string_literal: true

require "tempfile"
require "fileutils"
require "api_geteway/media/sanitization_error"
require "api_geteway/media/retryable_sanitization_error"
require "api_geteway/media/entropy_policy"
require "api_geteway/media/sanitizers/entropy_scanner"
require "api_geteway/media/sanitizers/virus_scanner"
require "api_geteway/media/sanitizers/image_sanitizer"
require "api_geteway/media/sanitizers/pdf_sanitizer"
require "api_geteway/media/sanitizers/document_sanitizer"

module Admin
  module Services
    # Orchestrates the full media-file sanitization pipeline:
    #
    #   1. Atomically claim the row (quarantined → scanning, SKIP LOCKED).
    #      Returns Success(:skipped) if another worker already holds it.
    #   2. Entropy scan (Ractor — runs on a separate CPU core immediately).
    #      Skipped for inherently-compressed/container types (EntropyPolicy).
    #   3. Virus scan (ClamAV subprocess, sequential on this thread).
    #   4. Await entropy result.
    #   5. Type-specific sanitization (vips / Ghostscript / exiftool).
    #   6. Upload sanitized file to clean bucket.
    #   7. mark_clean (terminal success) + SSE notify.
    #
    # ## Failure handling
    #
    # Two distinct error types drive different recovery paths:
    #
    #   RetryableSanitizationError — scanner unavailable, subprocess timeout,
    #     transient I/O.  The row is rescheduled with exponential backoff.
    #     After MAX_ATTEMPTS the relay poison-pills it to rejected.
    #
    #   SanitizationError — virus detected, macros present, structurally
    #     corrupt bytes, entropy exceeded.  The row is terminally rejected.
    #     Retrying will never produce a different result.
    #
    # This service is dispatched both via BackgroundDispatcher (low-latency
    # nudge immediately after upload) and by SanitizerRelay (durable relay
    # that recovers stale jobs on restart).  The atomic claim_single prevents
    # double-processing.
    class SanitizeMediaFile < APIGeteway::Service
      include Deps[
        media_files:        "repos.media_file_repo",
        quarantine_storage: "media.quarantine",
        clean_storage:      "media.clean",
        media_uploader:     "media.uploader",
        redis:              "redis",
        logger:             "logger"
      ]

      def call(media_file_id)
        # Atomically claim the row.  Returns nil if another worker holds it or
        # the row is already in a terminal state (clean / rejected).
        record = media_files.claim_single(media_file_id)
        return Success(:skipped) unless record

        logger.info "[SanitizeMediaFile] starting " \
                    "id=#{record.id} mime=#{record.detected_mime} " \
                    "attempt=#{record.sanitize_attempts}"

        notify_status(record, "scanning")

        run_pipeline(record)

        notify_status(record, "clean")
        logger.info "[SanitizeMediaFile] completed id=#{record.id}"
        media_file_id
      rescue APIGeteway::Media::RetryableSanitizationError => e
        media_files.reschedule(media_file_id, error: e.class.name)
        notify_status(record, "scanning", reason: "retrying: #{e.class.name}") if record
        logger.warn "[SanitizeMediaFile] retrying id=#{media_file_id} exception_class=#{e.class.name}"
        throw_failure Failure([:retrying, "Upload scan will be retried"])
      rescue APIGeteway::Media::SanitizationError => e
        safe_reason = "Upload failed security validation"
        media_files.mark_rejected(media_file_id, reason: safe_reason)
        notify_status(record, "rejected", reason: safe_reason) if record
        logger.warn "[SanitizeMediaFile] rejected id=#{media_file_id}"
        throw_failure Failure([:rejected, safe_reason])
      rescue StandardError => e
        media_files.reschedule(media_file_id, error: e.class.name)
        notify_status(record, "scanning", reason: "retrying") if record
        logger.error "[SanitizeMediaFile] system error id=#{media_file_id} exception_class=#{e.class.name}"
        throw_failure Failure([:system_error, "Upload could not be processed"])
      end

      private

      def run_pipeline(record)
        ext  = mime_to_ext(record.detected_mime.to_s)
        data = download(record.storage_id)

        Tempfile.create(["media_sanitize_", ext]) do |tmpfile|
          tmpfile.binmode
          tmpfile.write(data)
          tmpfile.flush
          path = tmpfile.path

          # 1. Spawn Ractor for entropy in parallel (skipped for compressed types).
          entropy_ractor =
            if APIGeteway::Media::EntropyPolicy.entropy_meaningful?(record.detected_mime.to_s)
              spawn_entropy_ractor(data)
            end

          # 2. Virus scan (subprocess — blocks this thread while Ractor runs).
          av = APIGeteway::Media::Sanitizers::VirusScanner.scan(path)
          raise APIGeteway::Media::SanitizationError, av[:reason] unless av[:clean]

          # 3. Collect entropy result (blocks until Ractor finishes; nil when skipped).
          if entropy_ractor&.take
            raise APIGeteway::Media::SanitizationError,
                  "File rejected: suspiciously high byte entropy (possible hidden payload)"
          end

          # 4. Type-specific sanitization.
          sanitize_by_type(record.detected_mime.to_s, path)

          # 5. Upload sanitized bytes to clean bucket.
          clean_id = upload_clean(path, record.title)

          # 6. Persist + remove from quarantine.
          media_files.mark_clean(record.id, clean_storage_id: clean_id)
          quarantine_storage.delete(record.storage_id)
        end
      end

      # Streams the quarantine object to a local binary string.
      # Peak RAM = file size (bounded by MediaUploader::MAX_SIZE at upload).
      def download(storage_id)
        io = quarantine_storage.open(storage_id)
        io.read
      ensure
        io&.close
      end

      def spawn_entropy_ractor(data)
        shareable = data.b.freeze
        threshold = APIGeteway::Media::EntropyPolicy::SUSPICIOUS_THRESHOLD
        Ractor.new(shareable, threshold) do |bytes, limit|
          freq  = Hash.new(0)
          bytes.each_byte { |b| freq[b] += 1 }
          total = bytes.bytesize.to_f
          entropy = freq.values.sum { |c| p = c / total; -p * Math.log2(p) }
          entropy > limit
        end
      rescue Ractor::Error => e
        if ENV["MEDIA_REQUIRE_VIRUS_SCAN"] == "true"
          raise APIGeteway::Media::RetryableSanitizationError,
                "Entropy scanner is temporarily unavailable"
        end
        # Dev/test: compute inline synchronously
        freq  = Hash.new(0)
        data.each_byte { |b| freq[b] += 1 }
        total = data.bytesize.to_f
        entropy = freq.values.sum { |c| p = c / total; -p * Math.log2(p) }
        Struct.new(:value) { def take = value }.new(
          entropy > APIGeteway::Media::EntropyPolicy::SUSPICIOUS_THRESHOLD
        )
      end

      def sanitize_by_type(mime, path)
        case mime
        when *Admin::Structs::MediaFile::IMAGE_MIME
          APIGeteway::Media::Sanitizers::ImageSanitizer.sanitize(path)
        when "application/pdf"
          APIGeteway::Media::Sanitizers::PdfSanitizer.sanitize(path)
        when *Admin::Structs::MediaFile::DOC_MIME
          APIGeteway::Media::Sanitizers::DocumentSanitizer.sanitize(path)
        when *Admin::Structs::MediaFile::SPREADSHEET_MIME
          APIGeteway::Media::Sanitizers::DocumentSanitizer.sanitize(path)
        else
          raise APIGeteway::Media::SanitizationError, "No sanitizer for MIME type: #{mime}"
        end
      end

      def upload_clean(path, original_filename)
        io       = File.open(path, "rb")
        uploaded = media_uploader.new(:clean).upload(
          io,
          location: "clean/#{SecureRandom.uuid}/#{original_filename}"
        )
        uploaded.id
      ensure
        io&.close
      end

      # Publishes a media_file status-change event to the admin:events SSE channel
      # so connected clients can track sanitization progress in real time.
      # Failures are swallowed — SSE notification must never break the pipeline.
      def notify_status(record, status, reason: nil)
        payload = {
          resource:   "media_file",
          action:     "status_changed",
          id:         record.id,
          account_id: record.uploaded_by_account_id,
          status:     status,
        }
        payload[:reason] = reason if reason
        Admin::Events::RedisPublisher.new(redis: redis).call(payload)
      rescue StandardError
        nil
      end

      def mime_to_ext(mime)
        {
          "image/jpeg"  => ".jpg",
          "image/png"   => ".png",
          "image/gif"   => ".gif",
          "image/webp"  => ".webp",
          "image/heic"  => ".heic",
          "image/avif"  => ".avif",
          "application/pdf" => ".pdf",
          "application/vnd.openxmlformats-officedocument.wordprocessingml.document" => ".docx",
          "application/msword" => ".doc",
          "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" => ".xlsx",
          "application/vnd.ms-excel" => ".xls"
        }.fetch(mime, ".bin")
      end
    end
  end
end
