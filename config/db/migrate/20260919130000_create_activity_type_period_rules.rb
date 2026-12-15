# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table :activity_type_period_rules do
      primary_key :id
      foreign_key :activity_type_id, :activity_types, null: false, on_delete: :cascade
      column :period_kind, String, size: 30, null: false
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint(:activity_type_period_rules_period_kind_check) do
        period_kind =~ %w[lecture_week credit_week exam_session]
      end
      unique %i[activity_type_id period_kind], name: :ux_activity_type_period_rules
    end

    run <<~SQL
      INSERT INTO activity_type_period_rules (activity_type_id, period_kind)
      SELECT id,
             CASE
               WHEN lower(name) IN ('экзамен', 'экзамен') OR lower(short_name) IN ('экз', 'экзамен') THEN 'exam_session'
               WHEN lower(name) IN ('зачёт', 'зачет') OR lower(short_name) IN ('зач', 'зачёт', 'зачет') THEN 'credit_week'
               ELSE 'lecture_week'
             END
      FROM activity_types
      WHERE NOT EXISTS (
        SELECT 1 FROM activity_type_period_rules r
        WHERE r.activity_type_id = activity_types.id
      )
    SQL
  end
end
