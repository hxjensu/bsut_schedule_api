# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :holidays do
      add_column :makeup_date, Date
      add_index :makeup_date
      add_constraint(:holidays_makeup_date_differs_check,
                     Sequel.lit("makeup_date IS NULL OR makeup_date <> holiday_date"))
    end
  end
end
