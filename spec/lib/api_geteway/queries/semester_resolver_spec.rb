# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/queries/semester_resolver"

# Scoped spec: only the period_kind behavior this task adds. SemesterResolver's
# broader query surface (active_for_faculty/active_for_teacher/active_for_kafedra)
# is exercised indirectly through the portal request specs — see
# spec/slices/portal/requests/groups_periods_spec.rb, whose fixture-seeding style
# (raw SQL via db.run, chained through the FK graph) this spec mirrors, following
# the precedent in spec/lib/api_geteway/queries/schedule_grid_spec.rb.
RSpec.describe APIGeteway::Queries::SemesterResolver, type: :feature do
  subject(:resolver) { described_class.new(schedule_events_relation) }

  let(:schedule_events_relation) { Portal::Slice["relations.schedule_events"] }
  let(:db) { Hanami.app["db.rom"].gateways[:default].connection }

  before do
    db.run <<~SQL
      INSERT INTO faculties (id, name, short_name) VALUES (501, 'Test Faculty', 'TF')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO specialities (id, faculty_id, name, duration_of_study)
        VALUES (501, 501, 'Computer Science', 4)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_groups (id, speciality_id, year_of_admission)
        VALUES (501, 501, '2022-09-01'), (502, 501, '2022-09-01')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO semesters (id, number, start_year, end_year)
        VALUES (501, 1, 2026, 2027)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_group_semesters (id, group_id, semester_id, students_now, duration)
        VALUES (501, 501, 501, 30, 18), (502, 502, 501, 25, 18)
      ON CONFLICT (id) DO NOTHING;
    SQL

    # Group 501: semester + lecture_week + a gap (ordinary semester days,
    # no special period) + credit_week + exam_session.
    db.run <<~SQL
      INSERT INTO student_group_semester_periods
        (student_group_semester_id, period_kind, start_date, end_date)
        VALUES
          (501, 'semester',     '2026-09-01', '2027-01-25'),
          (501, 'lecture_week', '2026-09-01', '2026-11-30'),
          (501, 'credit_week',  '2026-12-01', '2026-12-07'),
          (501, 'exam_session', '2026-12-22', '2027-01-25')
      ON CONFLICT (student_group_semester_id, period_kind) DO NOTHING;
    SQL

    # Group 502: only configured with an exam_session that overlaps the SAME
    # date group 501 is in lecture_week on — proves the batched lookup
    # resolves each id independently rather than sharing one result.
    db.run <<~SQL
      INSERT INTO student_group_semester_periods
        (student_group_semester_id, period_kind, start_date, end_date)
        VALUES
          (502, 'semester',     '2026-09-01', '2027-01-25'),
          (502, 'exam_session', '2026-10-01', '2026-10-31')
      ON CONFLICT (student_group_semester_id, period_kind) DO NOTHING;
    SQL
  end

  describe "#special_period_kinds_for" do
    it "returns the active special period_kind per group-semester, batched in one call" do
      result = resolver.special_period_kinds_for(group_semester_ids: [501, 502], date: "2026-10-01")

      expect(result).to eq(501 => "lecture_week", 502 => "exam_session")
    end

    it "omits an id with no special period covering the date" do
      # 2026-12-10 is inside group 501's overall semester but in the gap
      # between credit_week (ends 12-07) and exam_session (starts 12-22).
      result = resolver.special_period_kinds_for(group_semester_ids: [501], date: "2026-12-10")

      expect(result).to eq({})
    end

    it "returns an empty hash without querying when given no ids" do
      expect(resolver.special_period_kinds_for(group_semester_ids: [], date: "2026-10-01")).to eq({})
    end
  end

  describe "#resolve_group_semester" do
    it "sets period_kind to the active special period on a date inside one" do
      context = resolver.resolve_group_semester(group_semester_id: 501, date: "2026-10-01")

      expect(context.period_kind).to eq("lecture_week")
    end

    it "falls back to the ordinary semester kind on a date in the gap between special periods" do
      context = resolver.resolve_group_semester(group_semester_id: 501, date: "2026-12-10")

      expect(context.period_kind).to eq("semester")
    end
  end
end
