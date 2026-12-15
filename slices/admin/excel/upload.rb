# frozen_string_literal: true

module Admin
  module Excel
    # Thin adapter that preserves the "excel.upload" dep key (injected by the
    # uploads action) while delegating all logic to Admin::Services::UploadFile.
    # This ensures the action and any existing specs require zero changes.
    class Upload < Admin::Operation
      include Deps[upload_file: "services.upload_file"]
      include Dry::Monads[:result]

      def call(file_param:, semester_id: nil, account_id: nil)
        step upload_file.call(file_param: file_param, semester_id: semester_id, account_id: account_id)
      end
    end
  end
end
