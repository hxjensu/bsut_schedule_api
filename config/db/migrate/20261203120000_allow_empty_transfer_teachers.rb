# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table :event_transfers do
      drop_constraint :event_transfers_teacher_overrides_check
      add_constraint(:event_transfers_teacher_overrides_check, Sequel.lit(
        "new_teacher_on_kafedra_ids IS NULL OR CASE WHEN jsonb_typeof(new_teacher_on_kafedra_ids) = 'array' THEN jsonb_array_length(new_teacher_on_kafedra_ids) BETWEEN 0 AND 2 ELSE FALSE END"
      ))
    end
  end

  down do
    alter_table :event_transfers do
      drop_constraint :event_transfers_teacher_overrides_check
      add_constraint(:event_transfers_teacher_overrides_check, Sequel.lit(
        "new_teacher_on_kafedra_ids IS NULL OR CASE WHEN jsonb_typeof(new_teacher_on_kafedra_ids) = 'array' THEN jsonb_array_length(new_teacher_on_kafedra_ids) BETWEEN 1 AND 2 ELSE FALSE END"
      ))
    end
  end
end
