# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :student_group_semester_periods do
      primary_key :id
      foreign_key :student_group_semester_id, :student_group_semesters, null: false, on_delete: :cascade

      column :period_kind, String, null: false
      column :start_date, Date, null: false
      column :end_date, Date, null: false
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint(:sgsp_period_kind_check) { period_kind =~ %w[lecture_week credit_week exam_session] }
      constraint(:sgsp_date_order_check) { end_date >= start_date }

      index %i[student_group_semester_id period_kind], name: :ux_group_semester_periods, unique: true
    end
  end
end
