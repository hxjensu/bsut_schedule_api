# frozen_string_literal: true

# Characterization spec — pins the output shape of Admin::Repos::StudentGroupRepo
# BEFORE Task 4 refactors it to delegate to the shared StudyingGroups PORO.
# If Task 4 accidentally changes a field name, type, or SQL result these specs will catch it.

RSpec.describe Admin::Repos::StudentGroupRepo, type: :feature do
  # NOTE: described_class.new works because spec_helper calls `require "hanami/prepare"`,
  # which boots the Hanami container and makes slice-local ROM relations resolvable.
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
    db.run <<~SQL
      INSERT INTO faculties (id, name, short_name) VALUES (1, 'Test Faculty', 'TF')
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
  end

  # ---------------------------------------------------------------------------
  # #studying_groups_for_faculty
  # ---------------------------------------------------------------------------
  describe "#studying_groups_for_faculty" do
    it "returns an array of StudyingGroupResult structs" do
      results = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1)
      expect(results).to all(be_a(APIGeteway::Queries::StudyingGroupResult))
    end

    it "computes course correctly from start_year minus year_of_admission year" do
      result = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1).first
      # 2023 - 2022 + 1 = 2
      expect(result.course).to eq(2)
    end

    it "returns correct speciality name" do
      result = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1).first
      expect(result.speciality_name).to eq("Computer Science")
    end

    it "returns correct group_semester_id" do
      result = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1).first
      expect(result.group_semester_id).to eq(1)
    end

    it "returns correct students_now count" do
      result = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1).first
      expect(result.students_now).to eq(30)
    end

    it "returns empty array for unknown faculty" do
      expect(repo.studying_groups_for_faculty(faculty_id: 9999, semester_id: 1)).to be_empty
    end

    it "returns empty array for unknown semester" do
      expect(repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 9999)).to be_empty
    end

    it "excludes groups whose course exceeds duration_of_study" do
      # Insert a group admitted in 2018 — course = 2023 - 2018 + 1 = 6, duration = 4 → excluded
      db.run <<~SQL
        INSERT INTO student_groups (id, speciality_id, year_of_admission)
          VALUES (2, 1, '2018-09-01')
        ON CONFLICT (id) DO NOTHING;
      SQL
      db.run <<~SQL
        INSERT INTO student_group_semesters (id, group_id, semester_id, students_now, duration)
          VALUES (2, 2, 1, 10, 18)
        ON CONFLICT (id) DO NOTHING;
      SQL

      results = repo.studying_groups_for_faculty(faculty_id: 1, semester_id: 1)
      group_ids = results.map(&:id)
      expect(group_ids).to include(1)
      expect(group_ids).not_to include(2)
    end
  end
end
