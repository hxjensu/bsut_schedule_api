# frozen_string_literal: true

module Admin
  module Actions
    module MediaFiles
      # GET /admin/media_files
      # Lists media files. Regular accounts only see their own uploads;
      # admin-tier roles see all.
      class Index < Admin::Action
        # "admin" was never a real role (see ROLES in Authentication::Contracts::Accounts)
        # — that branch was effectively super_admin-only, silently narrower than every
        # sibling media_files action's ADMIN_ROLES check (security review 2026-07-12 P4).
        ADMIN_ROLES = %w[super_admin faculty_admin kafedra_admin scheduler].freeze

        include Deps[
          repo:      "repos.media_file_repo",
          presenter: "presenters.media_file_presenter"
        ]

        def handle(request, response)
          page     = (request.params[:page]     || 1).to_i
          per_page = (request.params[:per_page] || 20).to_i

          files = if ADMIN_ROLES.include?(current_account.role)
            repo.all_recent(page: page, per_page: per_page)
          else
            repo.by_account(current_account.id, page: page, per_page: per_page)
          end

          present(request, response, presenter, files)
        end
      end
    end
  end
end
