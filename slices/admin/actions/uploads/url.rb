# frozen_string_literal: true

module Admin
  module Actions
    module Uploads
      # GET /admin/files/:id/url
      #
      # Returns a short-lived (15 min) presigned MinIO URL for an excel file.
      # The URL is opaque — it does not expose the bucket name or object key.
      # Only the uploader or an admin-tier role may fetch a URL, matching the
      # ownership scoping already enforced on GET /admin/media_files/:id/url.
      class Url < Admin::Action
        include Deps[
          repo:     "repos.excel_file_repo",
          url_svc:  "media.presigned_url_service"
        ]

        def handle(request, response)
          record = repo.find(request.params[:id].to_i)

          unless record
            response.status = 404
            response.body   = { error: "file not found" }.to_json
            return
          end

          unless owns_or_admin?(record)
            response.status = 403
            response.body   = { error: "forbidden" }.to_json
            return
          end

          unless record.storage_id
            response.status = 422
            response.body   = { error: "file has no stored object" }.to_json
            return
          end

          url = url_svc.excel_url(record.storage_id, filename: record.title)

          response.status = 200
          response.body   = {
            url:        url,
            expires_in: APIGeteway::Media::PresignedUrlService::EXPIRY_SECONDS,
            filename:   record.title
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
