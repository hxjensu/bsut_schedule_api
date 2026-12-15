# frozen_string_literal: true

ROM::SQL.migration do
  change do
    run "SET search_path TO public"

    # ── mv_teaching_load ──────────────────────────────────────────────────────
    run <<~SQL
      CREATE MATERIALIZED VIEW mv_teaching_load AS
      SELECT
        cs.id                   AS stream_id,
        cs.group_semester_id,
        cs.subject_id,
        cs.kafedra_id,
        cs.course,
        sgst.group_id,
        sg.year_of_admission    AS group_year_of_admission,
        sgst.students_now,
        sgst.semester_id,
        sem.start_year,
        sem.end_year,
        sem.number              AS semester_number,
        sp.id                   AS speciality_id,
        sp.name                 AS speciality_name,
        f.id                    AS faculty_id,
        f.name                  AS faculty_name,
        sub.name                AS subject_name,
        sub.short_name          AS subject_short_name,
        kaf.name                AS kafedra_name,
        slr.id                  AS requirement_id,
        slr.activity_type_id,
        at_.name                AS activity_type_name,
        slr.hours_assigned,
        slr.hours_per_event,
        slr.requires_consecutive_pairs,
        slr.split_strategy
      FROM curriculum_streams cs
      JOIN student_group_semesters sgst ON sgst.id  = cs.group_semester_id
      JOIN semesters sem                ON sem.id   = sgst.semester_id
      JOIN student_groups sg            ON sg.id    = sgst.group_id
      JOIN specialities sp              ON sp.id    = sg.speciality_id
      JOIN faculties f                  ON f.id     = sp.faculty_id
      JOIN subjects sub                 ON sub.id   = cs.subject_id
      JOIN kafedras kaf                 ON kaf.id   = cs.kafedra_id
      JOIN study_load_requirements slr  ON slr.stream_id = cs.id
      JOIN activity_types at_           ON at_.id   = slr.activity_type_id
      WITH DATA
    SQL

    run "CREATE UNIQUE INDEX idx_mv_teaching_load_req_id ON mv_teaching_load (requirement_id)"

    # ── mv_teacher_time_constraints ───────────────────────────────────────────
    run <<~SQL
      CREATE MATERIALIZED VIEW mv_teacher_time_constraints AS
      SELECT
        ttc.id                                                        AS constraint_id,
        ttc.teacher_id,
        (t.last_name || ' ' || t.first_name || ' ' || t.middle_name) AS teacher_fio,
        ttc.semester_id,
        sem.start_year,
        sem.end_year,
        sem.number                                                    AS semester_number,
        ttc.time_slot_id,
        ts.start_time                                                 AS time_slot_start_time,
        ts.end_time                                                   AS time_slot_end_time,
        ttc.week_type_id,
        wt.name                                                       AS week_type_name,
        ttc.day_of_week,
        ttc.is_available
      FROM teacher_time_constraints ttc
      JOIN teachers t    ON t.id   = ttc.teacher_id
      JOIN semesters sem ON sem.id = ttc.semester_id
      JOIN time_slots ts ON ts.id  = ttc.time_slot_id
      JOIN week_types wt ON wt.id  = ttc.week_type_id
      WITH DATA
    SQL

    run "CREATE UNIQUE INDEX idx_mv_teacher_constraints_id ON mv_teacher_time_constraints (constraint_id)"

    # ── mv_room_reservations ──────────────────────────────────────────────────
    run <<~SQL
      CREATE MATERIALIZED VIEW mv_room_reservations AS
      SELECT
        arr.id                                                        AS reference_id,
        arr.room_id,
        r.name                                                        AS room_name,
        r.number                                                      AS room_number,
        arr.priority_level,
        ta.id                                                         AS teaching_assignment_id,
        ta.teacher_on_kafedra_id,
        tok.teacher_id,
        (t.last_name || ' ' || t.first_name || ' ' || t.middle_name) AS teacher_fio,
        tok.kafedra_id,
        kaf.faculty_id,
        kaf.name                                                      AS kafedra_name,
        slr.id                                                        AS requirement_id,
        slr.activity_type_id,
        at_.name                                                      AS activity_type_name,
        cs.subject_id,
        sub.name                                                      AS subject_name,
        sub.short_name                                                AS subject_short_name,
        sgst.semester_id,
        sem.start_year,
        sem.end_year,
        sem.number                                                    AS semester_number
      FROM assignment_room_references arr
      JOIN rooms r                      ON r.id   = arr.room_id
      JOIN teaching_assignments ta      ON ta.id  = arr.teaching_assignment_id
      JOIN teacher_on_kafedras tok      ON tok.id = ta.teacher_on_kafedra_id
      JOIN teachers t                   ON t.id   = tok.teacher_id
      JOIN kafedras kaf                 ON kaf.id = tok.kafedra_id
      JOIN study_load_requirements slr  ON slr.id = ta.load_requirement_id
      JOIN curriculum_streams cs        ON cs.id  = slr.stream_id
      JOIN subjects sub                 ON sub.id = cs.subject_id
      JOIN activity_types at_           ON at_.id = slr.activity_type_id
      JOIN student_group_semesters sgst ON sgst.id = cs.group_semester_id
      JOIN semesters sem                ON sem.id = sgst.semester_id
      WITH DATA
    SQL

    run "CREATE UNIQUE INDEX idx_mv_room_reservations_ref_id ON mv_room_reservations (reference_id)"

    # ── pg trigger: notify when excel_file marked processed ───────────────────
    run <<~SQL
      CREATE OR REPLACE FUNCTION notify_mv_refresh()
      RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        IF NEW.status = 'processed' AND (OLD.status IS NULL OR OLD.status <> 'processed') THEN
          PERFORM pg_notify('mv_refresh', NEW.id::text);
        END IF;
        RETURN NEW;
      END;
      $$
    SQL

    run <<~SQL
      CREATE TRIGGER trg_excel_files_mv_refresh
      AFTER UPDATE ON excel_files
      FOR EACH ROW EXECUTE FUNCTION notify_mv_refresh()
    SQL
  end
end
