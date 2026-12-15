# frozen_string_literal: true

# Spec 2: Group-related portal endpoints.
# Routes (from config/routes.rb):
#   GET /public/faculties/:faculty_id/groups   → faculties.groups
#   GET /public/groups/:group_semester_id/schedule → groups.schedule
#   GET /public/groups/:group_semester_id/now      → groups.now
#
# NOTE: Without Docker / running Postgres these specs will fail at the DB layer.
# They are syntactically correct (verified with `ruby -c`) and structurally
# follow the pattern in spec/requests/root_spec.rb.
# Run with:  bundle exec rspec spec/slices/portal/requests/groups_spec.rb

require "jwt"

RSpec.describe "Portal group endpoints", type: :request do
  # Mint a valid teacher token using the same secret as the test env.
  # OptionalTokenAuthentication resolves this to a CurrentAccount with role="teacher".
  let(:jwt_secret) { "test-secret-do-not-use-in-production" }

  let(:teacher_token) do
    now = Time.now.to_i
    payload = {
      sub: 42,
      role: "teacher",
      teacher_id: 42,
      scopes: { faculty_ids: [], kafedra_ids: [] },
      must_change_password: false,
      iat: now,
      exp: now + 900
    }
    JWT.encode(payload, jwt_secret, "HS256")
  end
  # -------------------------------------------------------------------------
  # GET /public/faculties/:faculty_id/groups
  # The server resolves groups against the selected anchor date (Moscow today by default).
  # -------------------------------------------------------------------------
  describe "GET /public/faculties/:faculty_id/groups" do
    context "without a date override" do
      it "returns the groups active on the server-resolved anchor date" do
        get "/public/faculties/1/groups"

        expect(last_response.status).to eq(200)
        body = JSON.parse(last_response.body)
        expect(body["groups"]).to be_an(Array)
        expect(body.dig("meta", "anchor_date")).to match(/\A\d{4}-\d{2}-\d{2}\z/)
      end
    end

    context "with faculty_id = 0 (not > 0)" do
      it "returns 422" do
        # faculty_id path param violates gt?: 0 constraint
        get "/public/faculties/0/groups"

        expect(last_response.status).to eq(422)
      end
    end

    context "with valid params" do
      it "returns groups and the selected anchor date" do
        get "/public/faculties/1/groups?date=2026-12-04"

        expect(last_response.status).to eq(200)
        body = JSON.parse(last_response.body)
        expect(body["groups"]).to be_an(Array)
        expect(body.dig("meta", "anchor_date")).to eq("2026-12-04")
      end
    end
  end

  # -------------------------------------------------------------------------
  # GET /public/groups/:group_semester_id/schedule
  # Contract: group_semester_id (integer, > 0) — provided as path param.
  # -------------------------------------------------------------------------
  describe "GET /public/groups/:group_semester_id/schedule" do
    it "returns the current occurrence window and metadata" do
      # NOTE: group_semester_id 1 is used as a realistic-looking value;
      # without DB data the repo returns an empty array which is still 200.
      get "/public/groups/1/schedule?date=2026-12-04"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body["occurrences"]).to be_an(Array)
      expect(body["transfers"]).to be_an(Array)
      expect(body["holidays"]).to be_an(Array)
      expect(body).to have_key("meta")
    end
  end

  # -------------------------------------------------------------------------
  # GET /public/groups/:group_semester_id/now
  # Contract: group_semester_id (integer, > 0), datetime (optional string).
  # -------------------------------------------------------------------------
  describe "GET /public/groups/:group_semester_id/now" do
    context "without datetime (current time used)" do
      it "returns 200 — no-class response is valid when outside slot hours" do
        get "/public/groups/1/now"

        expect(last_response.status).to eq(200)
      end
    end

    context "with datetime=not-a-date" do
      it "returns 422" do
        get "/public/groups/1/now?datetime=not-a-date"

        expect(last_response.status).to eq(422)
      end
    end

    context "with a valid ISO-8601 datetime" do
      it "returns 200" do
        get "/public/groups/1/now?datetime=2024-10-01T09:00:00"

        expect(last_response.status).to eq(200)
      end
    end

    context "with a teacher JWT" do
      it "returns 200 with has_class key in JSON:API attributes" do
        # NOTE: is_me enrichment tested with seeded event when Docker is available
        header "Authorization", "Bearer #{teacher_token}"
        get "/public/groups/1/now"

        expect(last_response.status).to eq(200)
        body = JSON.parse(last_response.body)
        # JSON:API shape: { data: { attributes: { has_class: } } }
        attributes = body.dig("data", "attributes")
        expect(attributes).to have_key("has_class")
      end
    end
  end
end
