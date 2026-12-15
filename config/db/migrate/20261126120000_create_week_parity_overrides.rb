# frozen_string_literal: true

ROM::SQL.migration do
  change do
    create_table(:week_parity_overrides) do
      primary_key :id
      Date :week_start, null: false, unique: true
      String :code, null: false
      check Sequel[:code] => %w[odd even]
      check Sequel.lit("EXTRACT(ISODOW FROM week_start) = 1")
    end
  end
end
