# frozen_string_literal: true

# Spec 4: Security regression — verifies the admin/portal auth boundary.
#
# After Tasks 7-12 introduced OptionalTokenAuthentication for the portal slice,
# this spec ensures admin endpoints still require a hard Bearer token and that
# the portal slice never issues a 401 (regardless of token presence/validity).
#
# Admin endpoints use TokenAuthentication (hard — missing token → 401).
# Portal endpoints use OptionalTokenAuthentication (lenient — no token → 200).
#
# NOTE: Without Docker / running Postgres the DB-layer calls inside the actions
# cannot complete, but the authentication guard runs BEFORE any DB access so the
# 401 assertions are valid even without a database connection.
# Run with:  bundle exec rspec spec/slices/portal/requests/security_spec.rb

RSpec.describe "Security regression", type: :request do
  # ---------------------------------------------------------------------------
  # Admin endpoints still require authentication
  # ---------------------------------------------------------------------------
  describe "Admin endpoints still require authentication" do
    it "GET /admin/faculties without token → 401" do
      get "/admin/faculties"

      expect(last_response.status).to eq(401)
    end

    it "GET /admin/teachers without token → 401" do
      get "/admin/teachers"

      expect(last_response.status).to eq(401)
    end

    it "GET /admin/kafedras without token → 401" do
      get "/admin/kafedras"

      expect(last_response.status).to eq(401)
    end

    it "GET /admin/rooms without token → 401" do
      get "/admin/rooms"

      expect(last_response.status).to eq(401)
    end

    it "GET /admin/semesters without token → 401" do
      get "/admin/semesters"

      expect(last_response.status).to eq(401)
    end

    it "GET /admin/teachers with garbage bearer → 401" do
      header "Authorization", "Bearer this_is_not_a_valid_jwt"
      get "/admin/teachers"

      expect(last_response.status).to eq(401)
    end
  end

  # ---------------------------------------------------------------------------
  # Portal does NOT enforce authentication
  # ---------------------------------------------------------------------------
  describe "Portal does NOT enforce authentication" do
    it "GET /public/faculties without token → not 401" do
      get "/public/faculties"

      expect(last_response.status).not_to eq(401)
    end

    it "GET /public/semesters without token → not 401" do
      get "/public/semesters"

      expect(last_response.status).not_to eq(401)
    end

    it "GET /public/kafedras without token → not 401" do
      get "/public/kafedras"

      expect(last_response.status).not_to eq(401)
    end

    it "GET /public/faculties with bad token → not 401" do
      header "Authorization", "Bearer definitely_not_valid"
      get "/public/faculties"

      # OptionalTokenAuthentication silently swallows invalid tokens.
      expect(last_response.status).not_to eq(401)
    end

    it "GET /public/teachers with bad token → not 401" do
      header "Authorization", "Bearer definitely_not_valid"
      get "/public/teachers"

      expect(last_response.status).not_to eq(401)
    end
  end

  # ---------------------------------------------------------------------------
  # Portal endpoints are GET-only (write verbs → 404 or 405)
  # ---------------------------------------------------------------------------
  describe "Portal endpoints are GET-only" do
    %w[/public/faculties /public/teachers /public/kafedras].each do |path|
      %w[post patch delete put].each do |verb|
        it "#{verb.upcase} #{path} → 404 or 405" do
          send(verb, path)

          expect([404, 405]).to include(last_response.status)
        end
      end
    end
  end
end
