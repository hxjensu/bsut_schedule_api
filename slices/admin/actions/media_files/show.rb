# frozen_string_literal: true

module Admin
  module Actions
    module MediaFiles
      # GET /admin/media_files/:id
      class Show < Admin::Action
        include Deps[
          repo:      "repos.media_file_repo",
          presenter: "presenters.media_file_presenter"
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

          present(request, response, presenter, record)
        end

        private

        # "admin" was never a real role — see media_files/index.rb (security review
        # 2026-07-12 P4).
        ADMIN_ROLES = %w[super_admin faculty_admin kafedra_admin scheduler].freeze

        def owns_or_admin?(record)
          ADMIN_ROLES.include?(current_account.role) ||
            record.uploaded_by_account_id == current_account.id
        end
      end
    end
  end
end
