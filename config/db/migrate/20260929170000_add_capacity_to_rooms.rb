# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :rooms do
      add_column :capacity, Integer
      add_constraint(:rooms_capacity_positive) { capacity.nil? | (capacity > 0) }
    end
  end
end
