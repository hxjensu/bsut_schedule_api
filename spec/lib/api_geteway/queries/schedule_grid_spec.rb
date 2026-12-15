# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/queries/schedule_grid"

# Scoped spec: only the two behaviors introduced by the LEFT JOIN rooms / expose
# load_requirement_id change (see docs/superpowers/sdd/.../task-4-brief.md).
#
# ScheduleGrid's broader query surface (all the for_* entry points, teacher/room
# scoping, etc.) is exercised indirectly through Admin::Repos::ScheduleEventRepo —
# see spec/slices/admin/repos/schedule_event_repo_spec.rb, whose fixture-seeding
# style (raw SQL via db.run, chained through the FK graph) this spec mirrors.
RSpec.describe APIGeteway::Queries::ScheduleGrid, type: :feature do
  subject(:grid) { described_class.new(schedule_events_relation) }

  let(:schedule_events_relation) { Admin::Slice["relations.schedule_events"] }
  let(:db) { Hanami.app["db.rom"].gateways[:default].connection }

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
      INSERT INTO subjects (id, name, short_name) VALUES (1, 'Programming', 'Prog')
      ON CONFLICT (id) DO NOTHING;
    SQL

    # -------------------------------------------------------------------------
    # Faculty -> Kafedra chain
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
    # Building -> Room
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
    # Speciality -> Student group -> Semester -> StudentGroupSemester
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
    # Curriculum stream -> Study load requirement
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

    # -------------------------------------------------------------------------
    # Schedule events: one with a room, one roomless (room_id: nil)
    # -------------------------------------------------------------------------
    db.run <<~SQL
      INSERT INTO schedule_events
        (id, load_requirement_id, time_slot_id, room_id, week_type_id,
         status, subgroup_number, day_of_week, is_manual_change)
        VALUES (1, 1, 1, 1, 1, 'scheduled', 0, 2, false)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO schedule_events
        (id, load_requirement_id, time_slot_id, room_id, week_type_id,
         status, subgroup_number, day_of_week, is_manual_change)
        VALUES (2, 1, 1, NULL, 1, 'scheduled', 0, 3, false)
      ON CONFLICT (id) DO NOTHING;
    SQL
  end

  describe "a class with no room assigned" do
    it "is still returned, with room fields nil" do
      rows = grid.for_group_semester(group_semester_id: 1)
      row = rows.find { |r| r.id == 2 }

      expect(row).not_to be_nil
      expect(row.room_id).to be_nil
      expect(row.room_name).to be_nil
      expect(row.room_number).to be_nil
    end
  end

  describe "load_requirement_id" do
    it "is present on every row" do
      rows = grid.for_group_semester(group_semester_id: 1)

      expect(rows).not_to be_empty
      rows.each do |row|
        expect(row.load_requirement_id).to eq(1)
      end
    end

    # Regression: ScheduleGridRow carrying load_requirement_id is necessary but not
    # sufficient — Admin::Serializers::ScheduleGridRowSerializer must also declare an
    # `attribute(:load_requirement_id)` or the field silently disappears before it
    # reaches the JSON the frontend consumes (the OccurrenceEditor auto-select bug).
    it "round-trips through Admin::Serializers::ScheduleGridRowSerializer" do
      rows = grid.for_group_semester(group_semester_id: 1)
      row = rows.find { |r| r.id == 1 }

      json = Admin::Serializers::ScheduleGridRowSerializer.new(row).serializable_hash
      attributes = json[:data][:attributes]

      expect(attributes[:load_requirement_id]).to eq(1)
    end
  end
end
