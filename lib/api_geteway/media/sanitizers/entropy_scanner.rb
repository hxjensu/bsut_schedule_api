# frozen_string_literal: true

require "api_geteway/media/entropy_policy"
require "api_geteway/media/retryable_sanitization_error"

module APIGeteway
  module Media
    module Sanitizers
      # Ractor-based Shannon entropy scanner.
      #
      # Measures information density across the file's byte distribution.
      # A value above ~7.5 bits/byte (see EntropyPolicy::SUSPICIOUS_THRESHOLD)
      # indicates compressed, encrypted, or otherwise random data — a strong
      # signal that the file contains a hidden payload or is not what its
      # extension claims.
      #
      # The calculation runs in an isolated Ractor on a separate CPU core,
      # completely in parallel with the ClamAV scan that follows it in the
      # pipeline.  Only pure Ruby + immediate values (integers, floats) are
      # used, making the closure fully Ractor-safe.
      #
      # NOTE: Call EntropyPolicy.entropy_meaningful?(mime) before invoking this
      # scanner — inherently-compressed types (images, PDF, OOXML) produce
      # near-max entropy regardless of content and should skip this check.
      #
      # ## Ractor failure modes
      #
      # When Ractors are unavailable (RUBY_DEBUG or unsupported platform):
      #   - MEDIA_REQUIRE_VIRUS_SCAN=true → raises RetryableSanitizationError
      #     (the job is rescheduled; this is an environment problem, not a file
      #     problem).
      #   - Flag unset (dev/test) → falls back to inline synchronous calculation
      #     so development workflows are not broken.
      class EntropyScanner
        # Threshold delegated to the canonical constant so there is a single
        # source of truth across the pipeline.
        SUSPICIOUS_THRESHOLD = APIGeteway::Media::EntropyPolicy::SUSPICIOUS_THRESHOLD

        # True in production environments that require strict scanning.
        REQUIRE_SCAN = ENV["MEDIA_REQUIRE_VIRUS_SCAN"] == "true"

        def self.suspicious?(data)
          new.suspicious?(data)
        end

        # Returns true when the file's byte entropy exceeds the threshold.
        # `data` must be a binary String (encoding: ASCII-8BIT / BINARY).
        def suspicious?(data)
          return false if data.nil? || data.empty?

          entropy_value(data) > SUSPICIOUS_THRESHOLD
        end

        private

        def entropy_value(data)
          shareable = data.b.freeze

          r = Ractor.new(shareable) do |bytes|
            freq = Hash.new(0)
            bytes.each_byte { |b| freq[b] += 1 }
            total = bytes.bytesize.to_f
            freq.values.sum { |count| p = count / total; -p * Math.log2(p) }
          end

          r.take
        rescue Ractor::Error => e
          if REQUIRE_SCAN
            raise APIGeteway::Media::RetryableSanitizationError,
                  "Entropy scanner is temporarily unavailable"
          end
          # Dev/test: compute inline synchronously (no parallelism, same result)
          warn "EntropyScanner Ractor failed exception_class=#{e.class.name}; falling back inline"
          inline_entropy(data.b)
        end

        def inline_entropy(bytes)
          freq  = Hash.new(0)
          bytes.each_byte { |b| freq[b] += 1 }
          total = bytes.bytesize.to_f
          freq.values.sum { |c| p = c / total; -p * Math.log2(p) }
        end
      end
    end
  end
end
