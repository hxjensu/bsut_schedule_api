# frozen_string_literal: true

module Admin
  module Actions
    module MediaFiles
      # GET /admin/media_files/:id/url
      #
      # Returns a 15-minute presigned URL for downloading a *clean* media file.
      # Only the uploader or an admin/super_admin may fetch a URL.
      # Returns 422 when the file is not yet clean (still quarantined, scanning, or rejected).
      class Url < Admin::Action
        include Deps[
          repo:    "repos.media_file_repo",
          url_svc: "media.presigned_url_service"
        ]

        def handle(request, response)
          record = repo.fetch(request.params[:id].to_i)

          unless record
            response.status = 404
            response.body   = { error: "media file not found" }.to_json
            return
          end

          unless owns_or_admin?(record)
            response.status = 403
            response.body   = { error: "forbidden" }.to_json
            return
          end

          unless record.clean?
            response.status = 422
            response.body   = {
              error:  "file is not yet available",
              status: record.status,
              reason: record.rejected? ? record.rejection_reason : nil
            }.compact.to_json
            return
          end

          url = url_svc.media_url(record.clean_storage_id, filename: record.title)

          response.status = 200
          response.body   = {
            url:        url,
            expires_in: APIGeteway::Media::PresignedUrlService::EXPIRY_SECONDS,
            filename:   record.title,
            mime_type:  record.detected_mime
          }.to_json
        end

        private

        ADMIN_ROLES = %w[super_admin faculty_admin kafedra_admin scheduler].freeze

        def owns_or_admin?(record)
          ADMIN_ROLES.include?(current_account.role) ||
            record.uploaded_by_account_id == current_account.id
        end
      end
    end
  end
end
