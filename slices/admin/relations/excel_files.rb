# frozen_string_literal: true

module Admin
  module Relations
    class ExcelFiles < Admin::DB::Relation
      schema :excel_files, infer: true
    end
  end
end
