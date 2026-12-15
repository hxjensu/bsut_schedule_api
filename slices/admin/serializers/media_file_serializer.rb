# frozen_string_literal: true

module Admin
  module Serializers
    class MediaFileSerializer < Admin::Serializer
      set_type :media_file

      attributes :title, :status, :detected_mime, :original_mime,
                 :file_size, :rejection_reason, :created_at, :updated_at

      # Derived entity attributes — computed on the struct, not in SQL
      attribute(:servable)         { |r| r.servable? }
      attribute(:formatted_size)   { |r| r.formatted_size }
      attribute(:file_type)        { |r|
        if r.image?       then "image"
        elsif r.pdf?      then "pdf"
        elsif r.document? then "document"
        elsif r.spreadsheet? then "spreadsheet"
        else "unknown"
        end
      }
    end
  end
end
