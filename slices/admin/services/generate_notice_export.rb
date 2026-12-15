# frozen_string_literal: true

require "securerandom"
require "stringio"
require "api_geteway/notices/pdf_renderer"

module Admin
  module Services
    # Executes one already-persisted export job. All reports come from the shared
    # TeacherNotice query, which resolves recurring events, one-date events and
    # transfers through ScheduleOccurrences before the PDF ever sees them.
    class GenerateNoticeExport < APIGeteway::Service
      include Deps[
        jobs: "repos.notice_export_job_repo",
        notices: "repos.teacher_notice_repo",
        storage: "notices.storage"
      ]

      def call(job_id:, worker_id:)
        job = jobs.claim(job_id, worker_id: worker_id)
        return :skipped unless job

        ensure_lease!(job, worker_id)
        reports = reports_for(job)
        raise "notice export source is no longer available" if reports.empty? || reports.any? { |report| !report.teacher || !report.semester_number }

        rendered = reports.map do |report|
          ensure_lease!(job, worker_id)
          [report, renderer.render(report)]
        end
        files = rendered.map { |report, pdf| store_teacher_pdf(job, report, pdf) }
        primary = if job.kind == "kafedra_batch"
                    ensure_lease!(job, worker_id)
                    store_merged_pdf(job, rendered.map(&:last))
                  else
                    files.fetch(0).slice(:storage_id, :filename).merge(role: "teacher", teacher_id: reports.fetch(0).teacher[:id])
                  end

        output_files = job.kind == "kafedra_batch" ? [primary, *files] : files
        jobs.complete(job.id, worker_id: worker_id, storage_id: primary.fetch(:storage_id), files: output_files)
        :done
      rescue StandardError => e
        jobs.fail(job_id, worker_id: worker_id, error: e.class.name)
        raise
      end

      private

      def reports_for(job)
        Array(job.teacher_ids).map do |teacher_id|
          notices.call(teacher_id: teacher_id.to_i, semester_id: job.semester_id.to_i, period_kind: job.period_kind)
        end
      end

      def store_teacher_pdf(job, report, pdf)
        filename = "izveshchenie-#{report.teacher[:id]}-#{job.period_kind}.pdf"
        storage_id = storage_key(job, "teachers/#{report.teacher[:id]}.pdf")
        storage.upload(StringIO.new(pdf), storage_id)
        { role: "teacher", teacher_id: report.teacher[:id], storage_id: storage_id, filename: filename }
      end

      def store_merged_pdf(job, pdfs)
        filename = "izveshcheniya-kafedra-#{job.kafedra_id}-#{job.period_kind}.pdf"
        storage_id = storage_key(job, "merged.pdf")
        storage.upload(StringIO.new(renderer.merge(pdfs)), storage_id)
        { role: "merged", storage_id: storage_id, filename: filename }
      end

      def storage_key(job, suffix)
        "notice_exports/#{job.id}/#{suffix}"
      end

      def ensure_lease!(job, worker_id)
        raise "notice export lease was lost" unless jobs.renew_lease(job.id, worker_id: worker_id)
      end

      def renderer
        @renderer ||= APIGeteway::Notices::PdfRenderer.new
      end
    end
  end
end
