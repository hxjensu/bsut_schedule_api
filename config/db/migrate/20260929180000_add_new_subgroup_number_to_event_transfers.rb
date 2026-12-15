# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :event_transfers do
      add_column :new_subgroup_number, Integer
      add_constraint(:event_transfers_new_subgroup_number_check) do
        Sequel.lit("new_subgroup_number IS NULL OR new_subgroup_number BETWEEN 0 AND 2")
      end
      add_constraint(:event_transfers_subgroup_requires_move_check) do
        Sequel.lit("transfer_type = 'moved' OR new_subgroup_number IS NULL")
      end
    end
  end
end
