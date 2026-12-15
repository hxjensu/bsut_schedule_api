# frozen_string_literal: true

module Admin
  module Serializers
    class ExcelFileSerializer < Admin::Serializer
      set_type :excel_file

      attributes :title, :original_filename, :status, :semester_id, :created_at, :updated_at

      # Expose only reconciliation diagnostics, not storage metadata or raw errors.
      attribute(:sync_quality) do |file|
        metadata = file.metadata
        metadata.respond_to?(:dig) ? metadata.dig("sync", "quality") : nil
      end

      attribute(:sync_diagnostics) do |file|
        metadata = file.metadata
        metadata.respond_to?(:dig) ? metadata.dig("sync", "diagnostics") : nil
      end
    end
  end
end
