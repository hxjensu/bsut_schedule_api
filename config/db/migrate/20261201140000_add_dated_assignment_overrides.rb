# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :event_transfers do
      add_column :new_teacher_on_kafedra_ids, :jsonb
      add_column :new_room_ids, :jsonb
      add_column :assignment_history, :jsonb, null: false, default: Sequel.lit("'[]'::jsonb")
      add_constraint(:event_transfers_teacher_overrides_check, Sequel.lit(
        "new_teacher_on_kafedra_ids IS NULL OR CASE WHEN jsonb_typeof(new_teacher_on_kafedra_ids) = 'array' THEN jsonb_array_length(new_teacher_on_kafedra_ids) BETWEEN 1 AND 2 ELSE FALSE END"
      ))
      add_constraint(:event_transfers_room_overrides_check, Sequel.lit(
        "new_room_ids IS NULL OR CASE WHEN jsonb_typeof(new_room_ids) = 'array' THEN jsonb_array_length(new_room_ids) BETWEEN 0 AND 2 ELSE FALSE END"
      ))
      add_constraint(:event_transfers_assignment_overrides_require_move_check, Sequel.lit(
        "transfer_type = 'moved' OR (new_teacher_on_kafedra_ids IS NULL AND new_room_ids IS NULL)"
      ))
      add_constraint(:event_transfers_assignment_history_check, Sequel.lit("jsonb_typeof(assignment_history) = 'array'"))
    end
  end
end
