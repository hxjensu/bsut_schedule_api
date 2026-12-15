ROM::SQL.migration do
  change do
    alter_table :teacher_schedule_wishes do
      add_foreign_key :load_requirement_id, :study_load_requirements, null: true, on_delete: :restrict
    end
    add_index :teacher_schedule_wishes, %i[load_requirement_id semester_id submitted_at],
              name: :teacher_schedule_wishes_load_idx
  end
end
