# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :account_scopes do
      add_index :faculty_id
      add_index :kafedra_id
    end

    alter_table :assignment_room_references do
      add_index :room_id
    end

    alter_table :audit_logs do
      add_index :user_id
    end

    alter_table :buildings do
      add_index :building_type_id
    end

    alter_table :curriculum_streams do
      add_index :group_semester_id
      add_index :kafedra_id
      add_index :subject_id
    end

    alter_table :event_teachers do
      add_index :event_id
      add_index :teacher_on_kafedra_id
      add_index [:event_id, :teacher_on_kafedra_id], unique: true, name: :event_teachers_event_tok_unique_idx
    end

    alter_table :event_transfers do
      add_index :created_by_id
      add_index :new_room_id
      add_index :new_time_slot_id
    end

    alter_table :excel_files do
      add_index :semester_id
    end

    alter_table :holidays do
      add_index :created_by_id
    end

    alter_table :kafedras do
      add_index :faculty_id
    end

    alter_table :map_room_graph_links do
      add_index :vertex_id
    end

    alter_table :map_rooms do
      add_index :map_building_id
    end

    alter_table :room_avialabilities do
      add_index :aviability_type_id
      add_index :room_id
    end

    alter_table :room_reservations do
      add_index :created_by_id
      add_index :teacher_id
      add_index :time_slot_id
    end

    alter_table :room_types do
      add_index :activity_type_id
    end

    alter_table :rooms do
      add_index :building_id
      add_index :room_type_id
    end

    alter_table :schedule_events do
      add_index :load_requirement_id
      add_index :time_slot_id
      add_index :week_type_id
    end

    alter_table :specialities do
      add_index :faculty_id
    end

    alter_table :student_group_semesters do
      add_index :semester_id
    end

    alter_table :student_groups do
      add_index :speciality_id
    end

    alter_table :study_load_requirements do
      add_index :activity_type_id
      add_index :stream_id
    end

    alter_table :teacher_on_kafedras do
      add_index :kafedra_id
    end

    alter_table :teacher_time_constraints do
      add_index :semester_id
      add_index :time_slot_id
      add_index :week_type_id
    end

    alter_table :teachers do
      add_index :academic_degree_id
      add_index :academic_title_id
      add_index :post_id
    end

    alter_table :teaching_assignments do
      add_index :load_requirement_id
      add_index :teacher_on_kafedra_id
    end

    alter_table :weekday_transfers do
      add_index :created_by_id
      add_index :student_group_id
    end
  end
end
