# frozen_string_literal: true

require "fileutils"
require "api_geteway/media/subprocess"

module APIGeteway
  module Media
    module Sanitizers
      # Flattens PDF files through Ghostscript to:
      #   - Strip all embedded metadata (XMP, DocInfo)
      #   - Remove JavaScript, embedded executables, and active content
      #   - Neutralise PDF-in-PDF polyglot attacks via full re-emit through pdfwrite
      #
      # Security notes:
      #   - `-dSAFER` (the GS >= 9.50 default) is kept explicit so the sandbox
      #     is never accidentally lifted by a future default change.
      #   - `--permit-file-read/write` scopes filesystem access to exactly the
      #     two temp paths; the PDF cannot reach anything else on disk.
      #   - Input path is validated to not start with `-` before being passed to
      #     Subprocess.run to prevent flag-smuggling on the positional argv.
      #
      # ## Subprocess timeout
      #
      # Ghostscript runs via Subprocess.run with a hard wall-clock timeout
      # (MEDIA_SANITIZE_TIMEOUT, default 30s).  A decompression bomb PDF that
      # expands to gigabytes will time out and raise RetryableSanitizationError
      # rather than pinning the worker thread indefinitely.
      class PdfSanitizer
        GS_BIN = ENV.fetch("GHOSTSCRIPT_BIN", "gs")

        BASE_ARGS = %w[
          -dBATCH
          -dNOPAUSE
          -dSAFER
          -dQUIET
          -sDEVICE=pdfwrite
          -dCompatibilityLevel=1.7
          -dPDFSETTINGS=/default
          -dEmbedAllFonts=true
          -dSubsetFonts=true
          -dCompressFonts=true
          -dDetectDuplicateImages=true
        ].freeze

        def self.sanitize(input_path, output_path = nil)
          new.sanitize(input_path, output_path)
        end

        def sanitize(input_path, output_path = nil)
          # Guard against flag smuggling: a path starting with '-' would be
          # interpreted as a Ghostscript flag by the argv parser.
          if input_path.to_s.start_with?("-")
            raise APIGeteway::Media::SanitizationError,
                  "Invalid input path: must not begin with '-'"
          end

          tmp = "#{input_path}.gs_out.pdf"

          # Scope filesystem access to only the two temp paths — the PDF cannot
          # read or write anything outside these two locations.
          path_permits = [
            "--permit-file-read=#{input_path}",
            "--permit-file-write=#{tmp}"
          ]

          _stdout, stderr, status = APIGeteway::Media::Subprocess.run(
            GS_BIN, *BASE_ARGS, *path_permits,
            "-sOutputFile=#{tmp}",
            "--", input_path
          )

          unless status.success?
            FileUtils.rm_f(tmp)
            raise APIGeteway::Media::SanitizationError, "Ghostscript failed: #{stderr.strip}"
          end

          dest = output_path || input_path
          FileUtils.mv(tmp, dest)
          true
        rescue Errno::ENOENT
          raise APIGeteway::Media::SanitizationError,
                "Ghostscript not found at '#{GS_BIN}'. Install ghostscript or set GHOSTSCRIPT_BIN."
        ensure
          FileUtils.rm_f(tmp) if tmp && File.exist?(tmp.to_s)
        end
      end
    end
  end
end
