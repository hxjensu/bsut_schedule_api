# frozen_string_literal: true

# Spec 1: Basic catalog endpoints — no DB fixtures required.
# The portal slice uses OptionalTokenAuthentication: anonymous requests and
# garbage bearer tokens must return 200, never 401.
#
# NOTE: Without Docker / running Postgres these specs will fail at the DB layer.
# They are syntactically correct (verified with `ruby -c`) and structurally
# follow the pattern in spec/requests/root_spec.rb.
# Run with:  bundle exec rspec spec/slices/portal/requests/catalog_spec.rb

RSpec.describe "Portal catalog endpoints", type: :request do
  # -------------------------------------------------------------------------
  # GET /public/faculties
  # -------------------------------------------------------------------------
  describe "GET /public/faculties" do
    it "returns 200 with a data key" do
      get "/public/faculties"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body).to have_key("data")
    end

    it "returns 200 for anonymous requests (no Authorization header)" do
      get "/public/faculties"

      expect(last_response.status).to eq(200)
    end

    it "returns 200 with a garbage bearer token (optional auth, never 401)" do
      header "Authorization", "Bearer garbage_token_xyz"
      get "/public/faculties"

      # OptionalTokenAuthentication silently ignores invalid tokens — never halts.
      expect(last_response.status).to eq(200)
    end
  end

  # -------------------------------------------------------------------------
  # GET /public/semesters
  # -------------------------------------------------------------------------
  describe "GET /public/semesters" do
    it "returns 200 with a data key" do
      get "/public/semesters"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body).to have_key("data")
    end
  end

  # -------------------------------------------------------------------------
  # GET /public/kafedras
  # -------------------------------------------------------------------------
  describe "GET /public/kafedras" do
    it "returns 200 with a data key" do
      get "/public/kafedras"

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body).to have_key("data")
    end
  end

  # -------------------------------------------------------------------------
  # GET /public/teachers — validation failures
  # -------------------------------------------------------------------------
  describe "GET /public/teachers" do
    context "when q param is less than 2 characters" do
      it "returns 422" do
        get "/public/teachers?q=a"

        expect(last_response.status).to eq(422)
      end
    end

    context "when per_page exceeds 100" do
      it "returns 422" do
        get "/public/teachers?per_page=200"

        expect(last_response.status).to eq(422)
      end
    end

    context "with a valid q param (2+ chars)" do
      it "returns 200 with a data key" do
        get "/public/teachers?q=iv"

        expect(last_response.status).to eq(200)
        body = JSON.parse(last_response.body)
        expect(body).to have_key("data")
      end
    end
  end
end
