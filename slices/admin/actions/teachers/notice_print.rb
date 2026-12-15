# frozen_string_literal: true

require "securerandom"

module Admin
  module Actions
    module Teachers
      # GET /admin/teachers/:teacher_id/notices/print?semester_id=&period_kind=
      #
      # Preserves the documented GET path while returning a durable queued job. The
      # client polls its status URL; a nudge starts small exports promptly but is not
      # relied on for completion.
      class NoticePrint < Admin::Action
        authorize_as resource: "notice_exports", action: :create

        include Deps[
          jobs: "repos.notice_export_job_repo",
          source: "repos.notice_export_source_repo",
          access: "services.notice_export_access",
          generate: "services.generate_notice_export",
          dispatcher: "background.dispatcher",
          validation_contract: "contracts.teachers.notice_print_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          teacher_id = request.params[:teacher_id].to_i
          semester_id = request.params[:semester_id].to_i
          return render_json(response, { error: "teacher not found" }, status: 404) unless source.teacher?(teacher_id)
          return render_json(response, { error: "semester not found" }, status: 404) unless source.semester?(semester_id)
          return render_json(response, { error: "forbidden" }, status: 403) unless access.allowed_for_teacher?(account: current_account, teacher_id: teacher_id)

          job = jobs.enqueue(
            kind: "teacher", teacher_id: teacher_id, semester_id: semester_id,
            period_kind: request.params[:period_kind], teacher_ids: [teacher_id],
            requested_by_account_id: current_account.id
          )
          dispatch(job.id)
          render_json(response, queued_payload(request, job.id), status: 202)
        end

        private

        def dispatch(job_id)
          worker_id = "notice_export-nudge-#{Process.pid}-#{SecureRandom.hex(4)}"
          dispatcher.dispatch { generate.call(job_id: job_id, worker_id: worker_id) }
        end

        def queued_payload(request, job_id)
          { data: { id: job_id, status: "queued", status_url: status_url(request, job_id) } }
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
