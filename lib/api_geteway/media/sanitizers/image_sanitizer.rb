# frozen_string_literal: true

require "vips"
require "fileutils"
require "timeout"
require "api_geteway/media/retryable_sanitization_error"

module APIGeteway
  module Media
    module Sanitizers
      # Strips EXIF, XMP, IPTC, and all other metadata from images by
      # re-encoding through libvips with `strip: true`.
      #
      # The re-encode also normalises the pixel buffer, defeating polyglot
      # attacks (files that are simultaneously valid images AND executables).
      # Supported formats: JPEG, PNG, GIF, WebP, HEIC, AVIF.
      #
      # ## Decompression bomb protection
      #
      # Before encoding, decoded pixel dimensions are checked against
      # MEDIA_IMAGE_MAX_PIXELS (default 100 MP = 10 000 × 10 000).  libvips
      # lazy-loads the image header without decoding the full pixel buffer, so
      # this check is fast and allocation-safe.  Images exceeding the limit are
      # rejected terminally (SanitizationError).
      #
      # ## Timeout
      #
      # The entire libvips operation is bounded by MEDIA_SANITIZE_TIMEOUT
      # (default 30s) via Timeout::timeout.  An expired operation raises
      # RetryableSanitizationError.  Note: Timeout.timeout is safe for blocking
      # C extensions only to the extent that libvips has no internal mutexes
      # that could be left locked; the pixel-cap check above makes true runaway
      # processing extremely unlikely.
      class ImageSanitizer
        # 100 MP — well above any thumbnail or document scan use case.
        # A 10 000 × 10 000 RGBA image is 400 MB uncompressed; above this we
        # assume the file is a decompression bomb or is simply out of scope.
        MAX_PIXELS = ENV.fetch("MEDIA_IMAGE_MAX_PIXELS", "100_000_000").delete("_").to_i
        TIMEOUT    = ENV.fetch("MEDIA_SANITIZE_TIMEOUT", "30").to_i

        def self.sanitize(input_path, output_path = nil)
          new.sanitize(input_path, output_path)
        end

        def sanitize(input_path, output_path = nil)
          dest = output_path || input_path
          # libvips' write_to_file infers the save format from the filename's
          # extension — a bare ".vips_tmp" suffix (appended after the real
          # extension) leaves no recognizable extension at all, so the write
          # always failed with "not a known file format" for every image,
          # regardless of content. Keep the real extension last instead.
          ext   = File.extname(input_path)
          tmp   = "#{input_path.delete_suffix(ext)}.vips_tmp#{ext}"
          image = nil

          Timeout.timeout(TIMEOUT) do
            image = Vips::Image.new_from_file(input_path, access: :sequential)

            pixel_count = image.width * image.height
            if pixel_count > MAX_PIXELS
              raise APIGeteway::Media::SanitizationError,
                    "Image rejected: #{pixel_count} pixels exceeds the " \
                    "#{MAX_PIXELS}-pixel limit (possible decompression bomb)"
            end

            image.write_to_file(tmp, strip: true)
            FileUtils.mv(tmp, dest)
            true
          end
        rescue Vips::Error => e
          FileUtils.rm_f(tmp) if tmp && File.exist?(tmp.to_s)
          raise APIGeteway::Media::SanitizationError, "Image processing failed"
        rescue Timeout::Error
          FileUtils.rm_f(tmp) if tmp && File.exist?(tmp.to_s)
          raise APIGeteway::Media::RetryableSanitizationError,
                "Image sanitization timed out after #{TIMEOUT}s"
        ensure
          # Eagerly free libvips memory; large images can exhaust the GC heap
          image&.respond_to?(:close) && image.close rescue nil
        end
      end
    end
  end
end
