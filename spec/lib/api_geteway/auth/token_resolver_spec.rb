# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/auth/current_account"
require_relative "../../../../lib/api_geteway/auth/token_resolver"

# ---------------------------------------------------------------------------
# Minimal stubs — no Hanami app boot required for these unit tests
# ---------------------------------------------------------------------------

module APIGeteway
  module Auth
    class TokenCodec
      # Sentinel error class — must exist for rescue clause in TokenResolver
      class Error < StandardError; end
    end
  end
end unless defined?(APIGeteway::Auth::TokenCodec)

RSpec.describe APIGeteway::Auth::TokenResolver do
  # A bare host class that includes the module so we can call instance methods
  # directly on a host object with a real injected token_codec.
  let(:fake_codec) { instance_double("APIGeteway::Auth::TokenCodec") }

  let(:host_class) do
    codec = fake_codec
    stored_account = double("stored account", active?: true, session_version: 1, token_claims: {
      sub: "uuid-42", session_version: 1, role: "teacher", roles: ["teacher"], teacher_id: 7,
      must_change_password: false, scopes: { faculty_ids: [], kafedra_ids: [] }, permission_grants: []
    })
    Class.new do
      include APIGeteway::Auth::TokenResolver

      define_method(:token_codec) { codec }
      define_method(:load_account_record) { |_id| stored_account }

      # Provide a minimal halt stub so require_role! / halt_* can be tested
      def halt(status, body = nil)
        raise "halt:#{status}:#{body}"
      end
    end
  end

  subject(:resolver) { host_class.new }

  # Minimal Rack-like request double
  def fake_request(authorization: nil)
    env = {}
    env["HTTP_AUTHORIZATION"] = authorization if authorization
    double("request",
           get_header: authorization,
           env: env).tap do |req|
      allow(req).to receive(:get_header).with("HTTP_AUTHORIZATION").and_return(authorization.to_s)
    end
  end

  let(:valid_claims) do
    { sub: "uuid-42", session_version: 1, role: "teacher", teacher_id: 7, must_change_password: false, scopes: {} }
  end

  # -------------------------------------------------------------------------
  # CURRENT_ACCOUNT_KEY
  # -------------------------------------------------------------------------
  describe "CURRENT_ACCOUNT_KEY" do
    it "is :api_geteway_current_account" do
      expect(described_class::CURRENT_ACCOUNT_KEY).to eq(:api_geteway_current_account)
    end
  end

  # -------------------------------------------------------------------------
  # resolve_current_account — happy path
  # -------------------------------------------------------------------------
  describe "#resolve_current_account" do
    context "with a valid Bearer token" do
      let(:request) { fake_request(authorization: "Bearer valid.jwt.token") }

      before do
        allow(fake_codec).to receive(:decode).with("valid.jwt.token").and_return(valid_claims)
        Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil
      end

      after { Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil }

      it "returns a CurrentAccount built from the decoded claims" do
        account = resolver.resolve_current_account(request)
        expect(account).to be_a(APIGeteway::Auth::CurrentAccount)
        expect(account.id).to eq("uuid-42")
        expect(account.role).to eq("teacher")
      end

      it "rejects a token after the stored account's authorization state changes" do
        changed = double("changed account", active?: true, session_version: 1, token_claims: {
          sub: "uuid-42", session_version: 1, role: "faculty_admin", roles: ["faculty_admin"], teacher_id: nil,
          must_change_password: false, scopes: { faculty_ids: [12], kafedra_ids: [] }, permission_grants: []
        })
        allow(resolver).to receive(:load_account_record).and_return(changed)
        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "rejects access tokens belonging to disabled or deleted accounts" do
        allow(resolver).to receive(:load_account_record).and_return(nil)
        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "rejects access tokens without a session version" do
        claims = valid_claims.reject { |key, _value| key == :session_version }
        allow(fake_codec).to receive(:decode).with("valid.jwt.token").and_return(claims)

        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "rejects access tokens from an older session version" do
        allow(fake_codec).to receive(:decode).with("valid.jwt.token")
          .and_return(valid_claims.merge(session_version: 2))

        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "stores the account in Thread.current" do
        resolver.resolve_current_account(request)
        expect(Thread.current[described_class::CURRENT_ACCOUNT_KEY]).to be_a(APIGeteway::Auth::CurrentAccount)
      end

      it "stores the account in request.env" do
        resolver.resolve_current_account(request)
        expect(request.env["api_geteway.current_account"]).to be_a(APIGeteway::Auth::CurrentAccount)
      end

      it "makes the account available via #current_account" do
        resolver.resolve_current_account(request)
        expect(resolver.current_account).to be_a(APIGeteway::Auth::CurrentAccount)
      end
    end

    # -----------------------------------------------------------------------
    context "when the Authorization header is absent (nil bearer)" do
      let(:request) { fake_request(authorization: nil) }

      it "returns nil" do
        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "does not call token_codec" do
        expect(fake_codec).not_to receive(:decode)
        resolver.resolve_current_account(request)
      end

      it "does not set Thread.current" do
        Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil
        resolver.resolve_current_account(request)
        expect(Thread.current[described_class::CURRENT_ACCOUNT_KEY]).to be_nil
      end
    end

    # -----------------------------------------------------------------------
    context "when the Authorization header is present but malformed (no Bearer prefix)" do
      let(:request) { fake_request(authorization: "Token abc123") }

      it "returns nil" do
        expect(resolver.resolve_current_account(request)).to be_nil
      end
    end

    # -----------------------------------------------------------------------
    context "when token_codec raises TokenCodec::Error (invalid/expired token)" do
      let(:request) { fake_request(authorization: "Bearer bad.jwt.token") }

      before do
        allow(fake_codec).to receive(:decode)
          .with("bad.jwt.token")
          .and_raise(APIGeteway::Auth::TokenCodec::Error, "signature invalid")
      end

      it "returns nil (does not re-raise)" do
        expect { resolver.resolve_current_account(request) }.not_to raise_error
        expect(resolver.resolve_current_account(request)).to be_nil
      end

      it "does not set Thread.current" do
        Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil
        resolver.resolve_current_account(request)
        expect(Thread.current[described_class::CURRENT_ACCOUNT_KEY]).to be_nil
      end
    end
  end

  # -------------------------------------------------------------------------
  # current_account
  # -------------------------------------------------------------------------
  describe "#current_account" do
    after { Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil }

    it "returns nil when Thread.current slot is empty" do
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil
      expect(resolver.current_account).to be_nil
    end

    it "returns whatever is stored in Thread.current" do
      sentinel = Object.new
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] = sentinel
      expect(resolver.current_account).to equal(sentinel)
    end
  end

  # -------------------------------------------------------------------------
  # clear_current_account
  # -------------------------------------------------------------------------
  describe "#clear_current_account" do
    after { Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil }

    it "sets Thread.current[CURRENT_ACCOUNT_KEY] to nil" do
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] = Object.new
      resolver.clear_current_account(double("req"), double("res"))
      expect(Thread.current[described_class::CURRENT_ACCOUNT_KEY]).to be_nil
    end
  end

  # -------------------------------------------------------------------------
  # bearer_token
  # -------------------------------------------------------------------------
  describe "#bearer_token" do
    it "extracts the raw token from a well-formed Bearer header" do
      req = fake_request(authorization: "Bearer my.jwt.here")
      expect(resolver.bearer_token(req)).to eq("my.jwt.here")
    end

    it "returns nil when the header is absent" do
      req = fake_request(authorization: nil)
      expect(resolver.bearer_token(req)).to be_nil
    end

    it "returns nil for a non-Bearer scheme" do
      req = fake_request(authorization: "Basic dXNlcjpwYXNz")
      expect(resolver.bearer_token(req)).to be_nil
    end
  end

  # -------------------------------------------------------------------------
  # require_role!
  # -------------------------------------------------------------------------
  describe "#require_role!" do
    after { Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil }

    it "does not halt when the current account's role is in the allowed list" do
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] =
        APIGeteway::Auth::CurrentAccount.new(id: "u1", role: "super_admin")
      expect { resolver.require_role!("super_admin", "faculty_admin") }.not_to raise_error
    end

    it "halts 403 when the current account's role is NOT in the allowed list" do
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] =
        APIGeteway::Auth::CurrentAccount.new(id: "u1", role: "teacher")
      expect { resolver.require_role!("super_admin") }.to raise_error(/halt:403/)
    end

    it "halts 403 when there is no current account" do
      Thread.current[described_class::CURRENT_ACCOUNT_KEY] = nil
      expect { resolver.require_role!("super_admin") }.to raise_error(/halt:403/)
    end
  end
end
