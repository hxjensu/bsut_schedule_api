# frozen_string_literal: true

module Admin
  module Repos
    class ExcelFileRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page: 1, per_page: 20)
        excel_files.order { created_at.desc }.page(page).per_page(per_page).to_a
      end

      def find_by_storage_id(id)
        excel_files.where(storage_id: id).one
      end

      def find(id)
        excel_files.where(id: id).one
      end

      private

      def aggregate
        excel_files
      end
    end
  end
end
