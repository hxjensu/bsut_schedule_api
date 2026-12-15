# frozen_string_literal: true

require "marcel"
require "json"

module APIGeteway
  module Excel
    # Validates excel/GeoJSON uploads against their claimed MIME type.
    #
    # Marcel falls back to the client-supplied filename/declared Content-Type
    # whenever magic-byte sniffing can't resolve a signature — true for the
    # OOXML/zip family and for JSON, neither of which have an unambiguous
    # magic byte. That means a plain-text file named "fake.xlsx" is
    # "detected" as a spreadsheet by Marcel alone. This validator closes that
    # gap by verifying the actual container/structure behind the detected type.
    module ContentValidator
      MAX_SIZE = ENV.fetch("EXCEL_MAX_FILE_SIZE", (20 * 1024 * 1024).to_s).to_i

      XLSX_TYPE    = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
      XLS_TYPE     = "application/vnd.ms-excel"
      GEOJSON_TYPE = "application/geo+json"
      JSON_TYPE    = "application/json"

      ZIP_MAGIC = "PK"
      OLE_MAGIC = "\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1".b

      # Returns nil when the file is valid, or a client-safe error string when it isn't.
      def self.error_for(io, filename:, declared_type:, size:)
        return "file too large (#{size} B) — max #{MAX_SIZE} B" if size > MAX_SIZE

        detected = Marcel::MimeType.for(io, name: filename, declared_type: declared_type)

        case detected
        when XLSX_TYPE
          "file does not have a valid .xlsx (OOXML/zip) structure" unless zip?(io)
        when XLS_TYPE
          "file does not have a valid .xls (OLE) structure" unless ole?(io)
        when "application/vnd.ms-excel.sheet.4"
          "file does not have a valid .xls (BIFF4) structure" unless biff4?(io)
        when GEOJSON_TYPE, JSON_TYPE
          "file is not valid JSON" unless json?(io)
        else
          "unsupported file type: #{detected}"
        end
      ensure
        io.rewind
      end

      def self.zip?(io)
        io.rewind
        io.read(2).to_s.b == ZIP_MAGIC
      end
      private_class_method :zip?

      def self.ole?(io)
        io.rewind
        io.read(8).to_s.b == OLE_MAGIC
      end
      private_class_method :ole?

      # Older Access exports can contain a raw BIFF4 worksheet without OLE.
      # Validate every record boundary and require EOF at the end of the stream.
      def self.biff4?(io)
        io.rewind
        data = io.read.to_s.b
        return false unless data.byteslice(0, 4) == "\x09\x04\x06\x00".b

        offset = 0
        while offset + 4 <= data.bytesize
          type, length = data.unpack("vv", offset: offset)
          offset += 4 + length
          return false if offset > data.bytesize
          return length.zero? && offset == data.bytesize if type == 0x000A
        end
        false
      end
      private_class_method :biff4?

      def self.json?(io)
        io.rewind
        JSON.parse(io.read)
        true
      rescue JSON::ParserError, EncodingError
        false
      end
      private_class_method :json?
    end
  end
end
