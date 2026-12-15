# frozen_string_literal: true

module Admin
  module Excel
    class Delete < Admin::Operation
      include Deps[
        "shrine",
        excel_files: "repos.excel_file_repo"
      ]
      include Dry::Monads[:result]

      def call(id:)
        file_record = step(find_record(id))

        uploaded_file = shrine.uploaded_file(id: file_record.storage_id, storage: :store)
        uploaded_file.delete

        excel_files.delete(id)

        :deleted
      end

      private

      def find_record(id)
        record = excel_files.find(id)
        record ? Success(record) : Failure[:not_found]
      end
    end
  end
end
