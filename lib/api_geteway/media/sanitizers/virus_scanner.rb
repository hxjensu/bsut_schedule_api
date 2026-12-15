# frozen_string_literal: true

require "shellwords"
require "clamby"
require "api_geteway/media/retryable_sanitization_error"

module APIGeteway
  module Media
    module Sanitizers
      # Wraps ClamAV via the `clamby` gem.
      #
      # Uses `clamscan` directly (no clamd daemon needed) — simpler Docker
      # setup at the cost of per-file startup time (~100-300 ms).  Swap
      # `Clamby.config[:daemonize]` to use clamd socket in production.
      #
      # ## Fail-closed mode (REQUIRE_SCAN)
      #
      # MEDIA_REQUIRE_VIRUS_SCAN=true forces fail-closed; =false forces fail-open
      # (escape hatch). Left unset, HANAMI_ENV=production defaults to fail-closed
      # and every other environment defaults to fail-open. When enabled:
      #   - ClamAV unavailable → raises RetryableSanitizationError (retry)
      #   - Scan error (nil result) → raises RetryableSanitizationError (retry)
      #   - Virus detected → returns { clean: false } as before (terminal)
      #
      # Fail-open (dev/test convenience): a missing scanner logs a warning and
      # lets the file through.
      class VirusScanner
        REQUIRE_SCAN =
          case ENV["MEDIA_REQUIRE_VIRUS_SCAN"]
          when "true" then true
          when "false" then false
          else ENV.fetch("HANAMI_ENV", "development") == "production"
          end

        def self.scan(file_path)
          new.scan(file_path)
        end

        # Returns { clean: true } or { clean: false, reason: "..." }.
        # May raise RetryableSanitizationError when REQUIRE_SCAN is true and
        # the scanner is unavailable or encounters an internal error.
        def scan(file_path)
          if REQUIRE_SCAN && !signatures_fresh?
            raise APIGeteway::Media::RetryableSanitizationError,
                  "VirusScanner: fresh signatures unavailable — upload scanning temporarily unavailable"
          end

          unless clamav_available?
            if REQUIRE_SCAN
              raise APIGeteway::Media::RetryableSanitizationError,
                    "VirusScanner: ClamAV not found — scan required in this environment"
            end
            warn "VirusScanner: ClamAV not found — skipping scan for #{File.basename(file_path)}"
            return { clean: true, reason: "scan skipped (ClamAV unavailable)" }
          end

          result = Clamby.safe?(file_path)

          if result == true
            { clean: true }
          elsif result.nil?
            # nil indicates an error in the scan itself (not a clean/infected verdict)
            if REQUIRE_SCAN
              raise APIGeteway::Media::RetryableSanitizationError,
                    "ClamAV returned an error scanning the file — scan required, cannot proceed"
            end
            { clean: false, reason: "ClamAV returned an error scanning the file" }
          else
            # false: virus or malicious content detected — always terminal
            { clean: false, reason: "ClamAV detected a virus or malicious content" }
          end
        rescue APIGeteway::Media::RetryableSanitizationError
          raise  # let retryable errors propagate unchanged
        rescue StandardError => e
          if REQUIRE_SCAN
            raise APIGeteway::Media::RetryableSanitizationError,
                  "Virus scanner failed to process the upload"
          end
          warn "VirusScanner failed exception_class=#{e.class.name}"
          { clean: false, reason: "Virus scanner failed to process the upload" }
        end

        private

        # Keep web/database startup independent of the signature CDN, but never
        # accept an upload using a stale or missing database in required mode.
        # This is evaluated per scan, so updater recovery needs no API restart.
        def signatures_fresh?
          checker = ENV.fetch("CLAMAV_FRESHNESS_CHECK", "/opt/antivirus/check-signatures.sh")
          directory = ENV.fetch("CLAMAV_DATABASE_DIRECTORY", "/var/lib/clamav")
          File.file?(checker) && system("sh", checker, directory,
                                       out: File::NULL, err: File::NULL)
        end

        def clamav_available?
          Clamby.scanner_exists?
        rescue StandardError
          false
        end
      end
    end
  end
end
