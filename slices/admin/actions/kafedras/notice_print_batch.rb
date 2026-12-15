# frozen_string_literal: true

require "securerandom"

module Admin
  module Actions
    module Kafedras
      # POST /admin/kafedras/:kafedra_id/notices/print_batch
      #
      # A batch always keeps individual PDFs as durable job files and additionally
      # produces one merged PDF for the print desk.
      class NoticePrintBatch < Admin::Action
        authorize_as resource: "notice_exports", action: :create

        include Deps[
          jobs: "repos.notice_export_job_repo",
          source: "repos.notice_export_source_repo",
          access: "services.notice_export_access",
          generate: "services.generate_notice_export",
          dispatcher: "background.dispatcher",
          validation_contract: "contracts.kafedras.notice_print_batch_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          kafedra_id = request.params[:kafedra_id].to_i
          attrs = request.params[:notices_batch]
          semester_id = attrs[:semester_id].to_i
          return render_json(response, { error: "department not found" }, status: 404) unless source.kafedra?(kafedra_id)
          return render_json(response, { error: "semester not found" }, status: 404) unless source.semester?(semester_id)

          teacher_ids = source.teacher_ids_for_kafedra(kafedra_id)
          return render_json(response, { errors: { notices_batch: ["department has no teachers"] } }, status: 422) if teacher_ids.empty?
          unless access.allowed_for_batch?(account: current_account, kafedra_id: kafedra_id, teacher_ids: teacher_ids)
            return render_json(response, { error: "forbidden" }, status: 403)
          end

          job = jobs.enqueue(
            kind: "kafedra_batch", kafedra_id: kafedra_id, semester_id: semester_id,
            period_kind: attrs[:period_kind], teacher_ids: teacher_ids,
            requested_by_account_id: current_account.id
          )
          dispatch(job.id)
          render_json(response, { data: { id: job.id, status: "queued", status_url: status_url(request, job.id) } }, status: 202)
        end

        private

        def dispatch(job_id)
          worker_id = "notice_export-nudge-#{Process.pid}-#{SecureRandom.hex(4)}"
          dispatcher.dispatch { generate.call(job_id: job_id, worker_id: worker_id) }
        end

        def status_url(request, job_id)
          scheme = request.env.fetch("rack.url_scheme", "http")
          host = request.env.fetch("HTTP_HOST", "localhost")
          "#{scheme}://#{host}/admin/notices/print_batch/#{job_id}"
        end
      end
    end
  end
end
