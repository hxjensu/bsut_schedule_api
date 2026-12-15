# frozen_string_literal: true

module Admin
  module Actions
    module Uploads
      class Create < Admin::Action
        # Explicit rather than relying on inference from the class name — this is
        # global curriculum-ingestion data, so it stays locked to the GLOBAL/super_admin
        # default tier (see WRITE_MATRIX's "uploads_excel" entry) deliberately, not by
        # omission.
        authorize_as resource: "uploads_excel", action: :create

        include Deps[
          operation:   "excel.upload",
          excel_files: "repos.excel_file_repo",
          presenter:   "presenters.excel_file_presenter"
        ]

        contract do
          params do
            required(:file).filled(:hash)
            optional(:semester_id).filled(:integer)
          end

          rule(:file) do
            valid_types = %w[
              application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
              application/vnd.ms-excel
              application/geo+json
              application/json
            ]
            unless valid_types.include?(value[:type])
              key.failure("unexpected file type: #{value[:type]}")
            end
          end
        end

        def handle(request, response)
          if request.params.valid?
            result = operation.call(
              file_param:  request.params[:file],
              semester_id: request.params[:semester_id],
              account_id:  current_account&.id
            )

            case result
            in Success(file_id)
              Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_ENTITY_ID_KEY] = file_id
              present(request, response, presenter, excel_files.fetch(file_id), status: 201)
            in Failure[:validation_error, messages]
              response.status = 422
              response.body = { errors: { file: Array(messages) } }.to_json
            end
          else
            response.status = 422
            response.body = { errors: request.params.errors.to_h }.to_json
          end
        rescue APIGeteway::Media::RetryableSanitizationError
          response.status = 503
          response.headers["Retry-After"] = "3600"
          response.body = { errors: { file: ["Malware scanning is temporarily unavailable"] } }.to_json
        end
      end
    end
  end
end
