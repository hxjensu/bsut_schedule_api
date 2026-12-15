# frozen_string_literal: true

module APIGeteway
  module Media
    # Decides whether the Shannon entropy check is a meaningful security signal
    # for a given MIME type.
    #
    # Inherently compressed or container formats (ZIP-based OOXML, OLE compound
    # documents, DEFLATE-compressed images, PDF) legitimately measure ~7.9–8.0
    # bits/byte — indistinguishable from "random" data. Running the entropy gate
    # on these types produces 100 % false positives while providing zero security
    # value: any malicious payload embedded in, say, a DOCX is still a
    # DEFLATE-compressed blob and therefore also near-max-entropy.
    #
    # For these types, security relies on:
    #   - Magic-byte MIME detection (Marcel), rejecting misidentified content before upload
    #   - Structural sanitizers: libvips re-encode (images), Ghostscript -dSAFER (PDF),
    #     ExifTool -all= (office documents) — these strip or re-emit the container,
    #     destroying any appended or embedded payload
    #   - ClamAV virus scan
    #
    # The entropy heuristic remains active and meaningful for future non-compressed
    # types (e.g. SVG, CSV, plain text, BMP) where low/structured entropy is expected.
    module EntropyPolicy
      # Canonical threshold — single source of truth used by both the inline
      # Ractor in SanitizeMediaFile and the reusable EntropyScanner.
      # Float is a Ractor-shareable immediate value.
      SUSPICIOUS_THRESHOLD = 7.5  # bits/byte (theoretical max = 8.0)

      # MIME types for which entropy is not a meaningful security signal because
      # their byte distribution is inherently near-max regardless of content.
      COMPRESSED_MIME = [
        # Images — DEFLATE/JPEG/HEIF lossy or lossless compression
        "image/jpeg",
        "image/png",
        "image/gif",
        "image/webp",
        "image/heic",
        "image/avif",
        # PDF — deflate-compressed streams
        "application/pdf",
        # OOXML word-processing (docx) — ZIP container
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        # Legacy Word OLE compound (doc) — compressed internal streams
        "application/msword",
        # OOXML spreadsheet (xlsx) — ZIP container
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        # Legacy Excel OLE compound (xls) — compressed internal streams
        "application/vnd.ms-excel",
      ].freeze

      # Returns true when the entropy check adds security value for the given MIME type.
      # Returns false for inherently compressed/container formats (see COMPRESSED_MIME).
      def self.entropy_meaningful?(mime)
        !COMPRESSED_MIME.include?(mime.to_s)
      end
    end
  end
end
