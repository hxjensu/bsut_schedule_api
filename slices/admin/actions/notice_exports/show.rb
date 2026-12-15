# frozen_string_literal: true

module Admin
  module Actions
    module NoticeExports
      # GET /admin/notices/print_batch/:job_id
      #
      # Status remains private. Once complete, each poll receives fresh 5-minute
      # signed URLs for the merged department file and the individual notices.
      class Show < Admin::Action
        authorize_as resource: "notice_exports", action: :read

        include Deps[
          jobs: "repos.notice_export_job_repo",
          access: "services.notice_export_access",
          url_svc: "media.presigned_url_service",
          validation_contract: "contracts.notice_exports.show_contract"
        ]

        def handle(request, response)
          return unless validate_or_render(validation_contract, request.params.to_h, response)

          job = jobs.fetch(request.params[:job_id])
          return render_json(response, { error: "notice export not found" }, status: 404) unless job
          return render_json(response, { error: "forbidden" }, status: 403) unless permitted?(job)

          render_json(response, { data: serialize(job) })
        end

        private

        def permitted?(job)
          if job.kind == "teacher"
            access.allowed_for_teacher?(account: current_account, teacher_id: job.teacher_id)
          else
            access.allowed_for_batch?(account: current_account, kafedra_id: job.kafedra_id, teacher_ids: job.teacher_ids)
          end
        end

        def serialize(job)
          payload = {
            id: job.id,
            kind: job.kind,
            status: job.status,
            semester_id: job.semester_id,
            period_kind: job.period_kind,
            status_url: "/admin/notices/print_batch/#{job.id}"
          }
          return payload unless job.status == "done"

          files = jobs.files_for(job.id)
          merged = files.find { |file| file.role == "merged" }
          teacher_files = files.select { |file| file.role == "teacher" }
          expires_at = (Time.now + APIGeteway::Media::PresignedUrlService::NOTICE_EXPIRY_SECONDS).utc.iso8601
          payload[:expires_at] = expires_at
          payload[:download_url] = signed_url(merged) if merged
          payload[:teacher_downloads] = teacher_files.map do |file|
            {
              teacher_id: file.teacher_id,
              filename: file.filename,
              download_url: signed_url(file)
            }
          end
          payload[:download_url] ||= signed_url(teacher_files.first) if teacher_files.length == 1
          payload
        end

        def signed_url(file)
          url_svc.notice_url(file.storage_id, filename: file.filename)
        end
      end
    end
  end
end
