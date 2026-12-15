# frozen_string_literal: true

module Admin
  module Actions
    module Uploads
      class Index < Admin::Action
        include Deps[
          excel_files: "repos.excel_file_repo",
          presenter:   "presenters.excel_file_presenter"
        ]

        def handle(request, response)
          list = excel_files.all_recent(
            page:     request.params[:page] || 1,
            per_page: request.params[:per_page] || 20
          )

          present(request, response, presenter, list)
        end
      end
    end
  end
end
