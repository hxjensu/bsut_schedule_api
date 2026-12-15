# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table(:student_groups) do
      add_column :funding_basis, String, null: false, default: "free"
      add_constraint(:student_groups_funding_basis_check, Sequel[:funding_basis] => %w[free paid])
    end
  end
end
