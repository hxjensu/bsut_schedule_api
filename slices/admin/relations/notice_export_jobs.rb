# frozen_string_literal: true

module Admin
  module Relations
    class NoticeExportJobs < Admin::DB::Relation
      schema :notice_export_jobs, infer: true
    end
  end
end
