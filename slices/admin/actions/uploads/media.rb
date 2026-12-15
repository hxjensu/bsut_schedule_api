# frozen_string_literal: true

module Admin
  module Actions
    module Uploads
      # POST /admin/uploads/media
      #
      # Accepts images (JPEG, PNG, GIF, WebP, HEIC, AVIF), PDF, DOCX, DOC, XLSX, and XLS.
      # Content type is determined by magic bytes — the client-supplied
      # Content-Type header is recorded but NOT trusted for security decisions.
      #
      # Response (201): the created media_file resource (status: "quarantined"),
      # with links.self / links.url / links.events per MediaFilePresenter.
      #
      # The file is sanitized asynchronously. Subscribe to GET /admin/stream
      # (see links.events) to receive live status_changed events for this
      # media_file id, or poll GET /admin/media_files/:id (see links.self).
      class Media < Admin::Action
        # Without this, the class name "Media" doesn't match the Create/Update/Destroy
        # suffix Admin::Action infers actions from, so it silently fell through to the
        # `:read` default — gated only by "is any admin-tier role" instead of a real write
        # tier, and skipped from audit_logs entirely (security review 2026-07-12 §3.4).
        authorize_as resource: "uploads_media", action: :create

        include Deps[
          service:     "services.upload_media",
          media_files: "repos.media_file_repo",
          presenter:   "presenters.media_file_presenter"
        ]

        def handle(request, response)
          file_param = request.params[:file]

          unless file_param.is_a?(Hash) && file_param[:tempfile]
            response.status = 422
            response.body   = { errors: { file: ["must be a multipart file upload"] } }.to_json
            return
          end

          result = service.call(
            file_param: file_param,
            account_id: current_account&.id
          )

          case result
          in Success(file_id)
            Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = file_id
            present(request, response, presenter, media_files.fetch(file_id), status: 201)
          in Failure[:validation_error, messages]
            response.status = 422
            response.body   = { errors: { file: Array(messages) } }.to_json
          end
        end
      end
    end
  end
end
