# frozen_string_literal: true

module Admin
  module Relations
    class NoticeExportFiles < Admin::DB::Relation
      schema :notice_export_files, infer: true
    end
  end
end
