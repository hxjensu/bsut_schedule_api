# frozen_string_literal: true

# GET /public/groups/:group_semester_id/periods
RSpec.describe "GET /public/groups/:group_semester_id/periods", type: :request, db: true do
  let(:db) { Hanami.app["db.rom"].gateways[:default].connection }

  before do
    db.run <<~SQL
      INSERT INTO faculties (id, name, short_name) VALUES (601, 'Test Faculty', 'TF')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO specialities (id, faculty_id, name, duration_of_study)
        VALUES (601, 601, 'Computer Science', 4)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_groups (id, speciality_id, year_of_admission)
        VALUES (601, 601, '2022-09-01')
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO semesters (id, number, start_year, end_year)
        VALUES (601, 1, 2026, 2027)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_group_semesters (id, group_id, semester_id, students_now, duration)
        VALUES (601, 601, 601, 30, 18)
      ON CONFLICT (id) DO NOTHING;
    SQL

    db.run <<~SQL
      INSERT INTO student_group_semester_periods
        (student_group_semester_id, period_kind, start_date, end_date)
        VALUES
          (601, 'semester',     '2026-09-01', '2027-01-25'),
          (601, 'lecture_week', '2026-09-01', '2026-11-30'),
          (601, 'credit_week',  '2026-12-01', '2026-12-07'),
          (601, 'exam_session', '2026-12-22', '2027-01-25')
      ON CONFLICT (student_group_semester_id, period_kind) DO NOTHING;
    SQL
  end

  context "with a group-semester that has configured periods" do
    it "returns every period ordered by start_date" do
      get "/public/groups/601/periods"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body["group_semester_id"]).to eq(601)
      expect(body["periods"].map { |p| p["period_kind"] }).to eq(
        %w[semester lecture_week credit_week exam_session]
      )
      expect(body["periods"].first).to eq(
        "period_kind" => "semester", "start_date" => "2026-09-01", "end_date" => "2027-01-25"
      )
    end
  end

  context "with a group-semester that has no configured periods" do
    it "returns 200 with an empty array" do
      get "/public/groups/999999/periods"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body).to eq("group_semester_id" => 999_999, "periods" => [])
    end
  end

  context "with group_semester_id = 0 (not > 0)" do
    it "returns 422" do
      get "/public/groups/0/periods"

      expect(last_response.status).to eq(422)
    end
  end

  context "period_kind end-to-end on the schedule endpoint (Task 1 + Task 2 integration)" do
    it "reflects the real active period on a date inside a special period" do
      get "/public/groups/601/schedule?date=2026-10-01"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body.dig("meta", "semester", "period_kind")).to eq("lecture_week")
    end

    it "falls back to the ordinary semester kind on a date with no special period active" do
      get "/public/groups/601/schedule?date=2026-12-10"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body.dig("meta", "semester", "period_kind")).to eq("semester")
    end
  end
end
