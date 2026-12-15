# frozen_string_literal: true

require "api_geteway/media/subprocess"

module APIGeteway
  module Media
    module Sanitizers
      # Strips document properties from OOXML files and metadata from legacy OLE files.
      #
      # ExifTool cannot write OOXML files. The bundled Python stdlib helper
      # validates and repacks DOCX/XLSX while clearing their document property
      # parts; ExifTool handles legacy OLE DOC/XLS files.
      #
      # ## VBA macro detection (OLE .doc / .xls)
      #
      # Before invoking ExifTool, OLE compound files are inspected for an
      # embedded `_VBA_PROJECT` directory entry — the canonical marker for a
      # VBA macro project.  Files containing macros are rejected terminally;
      # ExifTool's `-all=` cannot remove VBA streams from OLE containers.
      # OOXML macro-enabled packages and digitally signed packages are rejected.
      #
      # ## Subprocess timeout
      #
      # ExifTool runs via `Subprocess.run` with a hard wall-clock timeout
      # (MEDIA_SANITIZE_TIMEOUT, default 30s).  Expiry raises
      # RetryableSanitizationError so the job is rescheduled rather than
      # stranding the worker thread.
      #
      class DocumentSanitizer
        EXIFTOOL_BIN = ENV.fetch("EXIFTOOL_BIN", "exiftool")
        PYTHON_BIN = ENV.fetch("OOXML_PYTHON_BIN", "/usr/bin/python3")
        OOXML_HELPER = File.expand_path("../../../../bin/sanitize_ooxml.py", __dir__).freeze

        # OLE compound document magic bytes (doc, xls, ppt, and other OLE formats)
        OLE_MAGIC = "\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1".b.freeze

        # "_VBA_PROJECT" stored as UTF-16LE in OLE directory entries —
        # the definitive marker for an embedded VBA macro project.
        # OLE directory entries use Unicode (UTF-16LE) for all entry names.
        VBA_DIR_MARKER = "_\x00V\x00B\x00A\x00_\x00P\x00R\x00O\x00J\x00E\x00C\x00T\x00".b.freeze

        def self.sanitize(input_path, _output_path = nil)
          new.sanitize(input_path)
        end

        def sanitize(input_path)
          magic = File.binread(input_path, 8).to_s.b
          if magic.start_with?("PK\x03\x04".b)
            kind = File.extname(input_path).downcase == ".xlsx" ? "xlsx" : "docx"
            _stdout, stderr, status = APIGeteway::Media::Subprocess.run(
              PYTHON_BIN, OOXML_HELPER, kind, input_path
            )
            unless status.success?
              raise APIGeteway::Media::SanitizationError,
                    "OOXML validation/sanitization failed: #{stderr.strip}"
            end
            return true
          end

          unless magic.start_with?(OLE_MAGIC)
            raise APIGeteway::Media::SanitizationError,
                  "File rejected: expected an OOXML ZIP or OLE document"
          end

          detect_macros!(input_path)

          _stdout, stderr, status = APIGeteway::Media::Subprocess.run(
            EXIFTOOL_BIN, "-all=", "-overwrite_original", input_path
          )

          unless status.success?
            raise APIGeteway::Media::SanitizationError,
                  "ExifTool metadata strip failed: #{stderr.strip}"
          end

          true
        rescue Errno::ENOENT
          raise APIGeteway::Media::SanitizationError,
                "exiftool not found at '#{EXIFTOOL_BIN}'. Install exiftool or set EXIFTOOL_BIN."
        end

        private

        # Detects VBA macro projects in OLE compound documents (legacy .doc/.xls).
        # Called only for legacy OLE compound files (.doc/.xls).
        #
        # Reads only the first 8 bytes for the magic check; reads the full
        # file only when the magic matches (OLE).  Peak RAM cost: file size
        # (already bounded by MediaUploader::MAX_SIZE at the upload gate).
        def detect_macros!(file_path)
          content = File.binread(file_path).b
          if content.include?(VBA_DIR_MARKER)
            raise APIGeteway::Media::SanitizationError,
                  "File rejected: OLE document contains embedded VBA macros"
          end
        end
      end
    end
  end
end
