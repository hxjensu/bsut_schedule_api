# frozen_string_literal: true

ROM::SQL.migration do
  up do
    run <<~SQL
      WITH duplicate_memberships AS (
        SELECT id, teacher_id, kafedra_id,
               COUNT(*) OVER (PARTITION BY teacher_id, kafedra_id) AS duplicate_count
        FROM teacher_on_kafedras
      ), ranked_event_teachers AS (
        SELECT event_teachers.id,
               MAX(event_teachers.id) OVER (
                 PARTITION BY event_teachers.event_id,
                              duplicate_memberships.teacher_id,
                              duplicate_memberships.kafedra_id
               ) AS keep_event_teacher_id
        FROM event_teachers
        JOIN duplicate_memberships
          ON duplicate_memberships.id = event_teachers.teacher_on_kafedra_id
        WHERE duplicate_memberships.duplicate_count > 1
      )
      DELETE FROM event_teachers old_event_teacher
      USING ranked_event_teachers ranked
      WHERE old_event_teacher.id = ranked.id
        AND ranked.id <> ranked.keep_event_teacher_id;

      WITH duplicate_pairs AS (
        SELECT older.id AS old_id, kept.keep_id
        FROM teacher_on_kafedras older
        JOIN (
          SELECT teacher_id, kafedra_id, MAX(id) AS keep_id
          FROM teacher_on_kafedras
          GROUP BY teacher_id, kafedra_id
          HAVING COUNT(*) > 1
        ) kept USING (teacher_id, kafedra_id)
        WHERE older.id <> kept.keep_id
      )
      UPDATE event_teachers
      SET teacher_on_kafedra_id = pairs.keep_id
      FROM duplicate_pairs pairs
      WHERE event_teachers.teacher_on_kafedra_id = pairs.old_id;

      WITH duplicate_pairs AS (
        SELECT older.id AS old_id, kept.keep_id
        FROM teacher_on_kafedras older
        JOIN (
          SELECT teacher_id, kafedra_id, MAX(id) AS keep_id
          FROM teacher_on_kafedras
          GROUP BY teacher_id, kafedra_id
          HAVING COUNT(*) > 1
        ) kept USING (teacher_id, kafedra_id)
        WHERE older.id <> kept.keep_id
      )
      UPDATE teaching_assignments
      SET teacher_on_kafedra_id = pairs.keep_id
      FROM duplicate_pairs pairs
      WHERE teaching_assignments.teacher_on_kafedra_id = pairs.old_id;

      DELETE FROM teacher_on_kafedras older
      USING teacher_on_kafedras newer
      WHERE older.id < newer.id
        AND older.teacher_id = newer.teacher_id
        AND older.kafedra_id = newer.kafedra_id;
    SQL

    alter_table :teacher_on_kafedras do
      add_unique_constraint %i[teacher_id kafedra_id], name: :idx_teacher_on_kafedras_unique_membership
    end

    alter_table :teaching_assignments do
      drop_constraint :teaching_assignments_teacher_on_kafedra_id_fkey
      add_foreign_key [:teacher_on_kafedra_id], :teacher_on_kafedras,
        name: :teaching_assignments_teacher_on_kafedra_id_fkey, on_delete: :restrict
    end

    alter_table :event_teachers do
      drop_constraint :event_teachers_teacher_on_kafedra_id_fkey
      add_foreign_key [:teacher_on_kafedra_id], :teacher_on_kafedras,
        name: :event_teachers_teacher_on_kafedra_id_fkey, on_delete: :restrict
    end
  end

  down do
    alter_table :event_teachers do
      drop_constraint :event_teachers_teacher_on_kafedra_id_fkey
      add_foreign_key [:teacher_on_kafedra_id], :teacher_on_kafedras,
        name: :event_teachers_teacher_on_kafedra_id_fkey, on_delete: :cascade
    end

    alter_table :teaching_assignments do
      drop_constraint :teaching_assignments_teacher_on_kafedra_id_fkey
      add_foreign_key [:teacher_on_kafedra_id], :teacher_on_kafedras,
        name: :teaching_assignments_teacher_on_kafedra_id_fkey, on_delete: :cascade
    end

    alter_table :teacher_on_kafedras do
      drop_constraint :idx_teacher_on_kafedras_unique_membership
    end
  end
end
