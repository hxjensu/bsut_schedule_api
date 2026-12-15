# frozen_string_literal: true

# Characterization spec — pins the output shape of Admin::Repos::ScheduleEventRepo
# BEFORE Task 4 refactors it to delegate to the shared ScheduleGrid PORO.
# If Task 4 accidentally changes a field name, type, or SQL result these specs will catch it.

RSpec.describe Admin::Repos::ScheduleEventRepo, type: :feature do
  # NOTE: described_class.new works because spec_helper calls `require "hanami/prepare"`,
  # which boots the Hanami container and makes slice-local ROM relations resolvable.
  # Verified against Hanami::DB::Repo convention — no constructor args required.
  subject(:repo) { described_class.new }

  # ---------------------------------------------------------------------------
  # Shared seeding helper
  # ---------------------------------------------------------------------------
  # All fixture data is inserted via raw SQL on the ROM gateway connection.
  # DatabaseCleaner wraps each :db example in a transaction (see spec/support/db/cleaning.rb),
  # so every row is rolled back automatically after the example.
  # ---------------------------------------------------------------------------
  let(:db) { Hanami.app["db.rom"].gateways[:default].connection } # NOTE: verify slice gateway key if multi-DB

  before do
    # -------------------------------------------------------------------------
    # Leaf reference tables (no FK dependencies on each other)
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO building_types (id, name, short_name) VALUES (1, 'Main', 'M')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO activity_types (id, name, short_name) VALUES (1, 'Lecture', 'LEC')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO room_types (id, activity_type_id, name) VALUES (1, 1, 'Classroom')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO week_types (id, name, code) VALUES (1, 'Both', 'all')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO time_slots (id, call_number, start_time, end_time)
        VALUES (1, 1, '2000-01-01 08:30:00', '2000-01-01 10:05:00')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO posts (id, name, short_name) VALUES (1, 'Professor', 'Prof')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO academic_degrees (id, name, short_name) VALUES (1, 'Doctor of Science', 'Dr')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO academic_titles (id, name, short_name) VALUES (1, 'Full Professor', 'FP')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO subjects (id, name, short_name) VALUES (1, 'Programming', 'Prog')
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Faculty → Kafedra chain
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO faculties (id, name, short_name) VALUES (1, 'Test Faculty', 'TF')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO kafedras (id, faculty_id, name, short_name) VALUES (1, 1, 'CS Dept', 'CS')
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Teacher (post/degree/title already inserted; kafedra_id dropped from teachers table)
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO teachers (id, post_id, academic_degree_id, academic_title_id,
                            first_name, middle_name, last_name, sovmestitel)
        VALUES (1, 1, 1, 1, 'Ivan', 'Ivanovich', 'Ivanov', 0)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO teacher_on_kafedras (id, teacher_id, kafedra_id, pochasovoy)
        VALUES (1, 1, 1, 0)
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Building → Room
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO buildings (id, building_type_id, number) VALUES (1, 1, 1)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO rooms (id, building_id, room_type_id, name, number)
        VALUES (1, 1, 1, 'Aula', '101')
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Speciality → Student group → Semester → StudentGroupSemester
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO specialities (id, faculty_id, name, duration_of_study)
        VALUES (1, 1, 'Computer Science', 4)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_groups (id, speciality_id, year_of_admission)
        VALUES (1, 1, '2022-09-01')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO semesters (id, number, start_year, end_year)
        VALUES (1, 1, 2023, 2024)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_group_semesters (id, group_id, semester_id, students_now, duration)
        VALUES (1, 1, 1, 30, 18)
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Curriculum stream → Study load requirement → Schedule event → EventTeacher
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO curriculum_streams (id, group_semester_id, subject_id, kafedra_id)
        VALUES (1, 1, 1, 1)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO study_load_requirements (id, stream_id, activity_type_id, hours_per_event)
        VALUES (1, 1, 1, 2)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO schedule_events
        (id, load_requirement_id, time_slot_id, room_id, week_type_id,
         status, subgroup_number, day_of_week, is_manual_change)
        VALUES (1, 1, 1, 1, 1, 'scheduled', 0, 2, false)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO event_teachers (id, event_id, teacher_on_kafedra_id)
        VALUES (1, 1, 1)
      ON CONFLICT (id) DO NOTHING;
    SQL
  end

  # ---------------------------------------------------------------------------
  # #for_faculty_in_semester
  # ---------------------------------------------------------------------------
  describe "#for_faculty_in_semester" do
    it "returns an array of ScheduleGridRow structs" do
      rows = repo.for_faculty_in_semester(faculty_id: 1, semester_id: 1)
      expect(rows).to all(be_a(APIGeteway::Queries::ScheduleGridRow))
    end

    it "returns a row with correct field values" do
      row = repo.for_faculty_in_semester(faculty_id: 1, semester_id: 1).first
      expect(row.id).to eq(1)
      expect(row.day_of_week).to eq(2)
      expect(row.subgroup_number).to eq(0)
      expect(row.status).to eq("scheduled")
      expect(row.room_id).to eq(1)
      expect(row.room_name).to eq("Aula")
      expect(row.subject_name).to eq("Programming")
      expect(row.kafedra_name).to eq("CS Dept")
      expect(row.group_semester_id).to eq(1)
      expect(row.course).to eq(2) # 2023 - 2022 + 1 = 2
      expect(row.speciality_name).to eq("Computer Science")
      expect(row.group_display_name).to eq("Computer Science-21")
    end

    it "includes teacher data in the teachers array" do
      row = repo.for_faculty_in_semester(faculty_id: 1, semester_id: 1).first
      expect(row.teachers).to be_a(Array)
      expect(row.teachers).not_to be_empty
      expect(row.teachers.first["last_name"]).to eq("Ivanov")
    end

    it "returns empty array for non-existent faculty" do
      expect(repo.for_faculty_in_semester(faculty_id: 9999, semester_id: 1)).to be_empty
    end

    it "returns empty array for non-existent semester" do
      expect(repo.for_faculty_in_semester(faculty_id: 1, semester_id: 9999)).to be_empty
    end
  end

  # ---------------------------------------------------------------------------
  # #for_group_semester
  # ---------------------------------------------------------------------------
  describe "#for_group_semester" do
    it "returns rows for the correct group_semester" do
      rows = repo.for_group_semester(group_semester_id: 1)
      expect(rows).not_to be_empty
      expect(rows.first.group_semester_id).to eq(1)
    end

    it "returns ScheduleGridRow structs with all key fields" do
      row = repo.for_group_semester(group_semester_id: 1).first
      expect(row).to be_a(APIGeteway::Queries::ScheduleGridRow)
      expect(row.teachers).to be_a(Array)
    end

    it "returns empty array for non-existent group_semester" do
      expect(repo.for_group_semester(group_semester_id: 9999)).to be_empty
    end
  end
end

# ---------------------------------------------------------------------------
# #batch_events
# ---------------------------------------------------------------------------
# Keep batch-event examples in a separate group so their FK fixtures stay isolated.
RSpec.describe Admin::Repos::ScheduleEventRepo, type: :feature do
  subject(:repo) { described_class.new }

  let(:db) { Hanami.app["db.rom"].gateways[:default].connection }

  before do
    db.run <<~SQL
      INSERT INTO building_types (id, name, short_name) VALUES (1, 'Main', 'M')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO activity_types (id, name, short_name) VALUES (1, 'Lecture', 'LEC')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO room_types (id, activity_type_id, name) VALUES (1, 1, 'Classroom')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO week_types (id, name, code) VALUES (1, 'Both', 'all')
      ON CONFLICT (id) DO NOTHING;
    SQL

    # Corrected version of the buggy fixture above: start_time/end_time are
    # `timestamp without time zone`, so they need a full timestamp literal,
    # not a bare time-of-day string.
    db.run <<~SQL
      INSERT INTO time_slots (id, call_number, start_time, end_time)
        VALUES (1, 1, '2000-01-01 08:30:00', '2000-01-01 10:05:00')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO faculties (id, name, short_name) VALUES (1, 'Test Faculty', 'TF')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO kafedras (id, faculty_id, name, short_name) VALUES (1, 1, 'CS Dept', 'CS')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO buildings (id, building_type_id, number) VALUES (1, 1, 1)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO rooms (id, building_id, room_type_id, name, number)
        VALUES (1, 1, 1, 'Aula', '101')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO subjects (id, name, short_name) VALUES (1, 'Programming', 'Prog')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO specialities (id, faculty_id, name, duration_of_study)
        VALUES (1, 1, 'Computer Science', 4)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_groups (id, speciality_id, year_of_admission)
        VALUES (1, 1, '2022-09-01')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO semesters (id, number, start_year, end_year)
        VALUES (1, 1, 2023, 2024)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_group_semesters (id, group_id, semester_id, students_now, duration)
        VALUES (1, 1, 1, 30, 18)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO curriculum_streams (id, group_semester_id, subject_id, kafedra_id)
        VALUES (1, 1, 1, 1)
      ON CONFLICT (id) DO NOTHING;
    SQL

    # lr1/lr2/lr3: three separate load requirements on the same stream, so
    # `first`/`second` below simulate distinct groups sharing one stream
    # lecture (the real-world batch_events scenario) while `unrelated` uses
    # a third, unrelated requirement.
    db.run <<~SQL
      INSERT INTO study_load_requirements (id, stream_id, activity_type_id, hours_per_event)
        VALUES (1, 1, 1, 2)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO study_load_requirements (id, stream_id, activity_type_id, hours_per_event)
        VALUES (2, 1, 1, 2)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO study_load_requirements (id, stream_id, activity_type_id, hours_per_event)
        VALUES (3, 1, 1, 2)
      ON CONFLICT (id) DO NOTHING;
    SQL
  end

  describe "#batch_events" do
    it "returns every row created with the caller's event_batch_id" do
      first = repo.create(load_requirement_id: 1, time_slot_id: 1, room_id: 1, week_type_id: 1,
                           day_of_week: 1, status: "scheduled",
                           event_batch_id: "11111111-1111-1111-1111-111111111111")
      second = repo.create(load_requirement_id: 2, time_slot_id: 1, room_id: 1, week_type_id: 1,
                            day_of_week: 1, status: "scheduled",
                            event_batch_id: "11111111-1111-1111-1111-111111111111")
      unrelated = repo.create(load_requirement_id: 3, time_slot_id: 1, room_id: 1, week_type_id: 1,
                               day_of_week: 2, status: "scheduled",
                               event_batch_id: "22222222-2222-2222-2222-222222222222")

      result_ids = repo.batch_events(first.id).map(&:id)

      expect(result_ids).to contain_exactly(first.id, second.id)
      expect(result_ids).not_to include(unrelated.id)
    end

    it "returns an empty array for an id that doesn't exist" do
      expect(repo.batch_events(-1)).to eq([])
    end
  end
end
