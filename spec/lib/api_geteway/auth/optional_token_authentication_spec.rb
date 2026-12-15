# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/auth/current_account"
require_relative "../../../../lib/api_geteway/auth/optional_token_authentication"

# ---------------------------------------------------------------------------
# Minimal stubs — no Hanami app boot required for these unit tests
# ---------------------------------------------------------------------------

module APIGeteway
  module Auth
    class TokenCodec
      class Error < StandardError; end
    end
  end
end unless defined?(APIGeteway::Auth::TokenCodec)

RSpec.describe APIGeteway::Auth::OptionalTokenAuthentication do
  # ---------------------------------------------------------------------------
  # Fake action class that mirrors what Hanami::Action does:
  #   - before/after register callbacks on the class
  #   - call(request, response) runs before → handle → after
  # ---------------------------------------------------------------------------
  let(:fake_codec) { instance_double("APIGeteway::Auth::TokenCodec") }

  let(:action_class) do
    codec = fake_codec
    stored_account = double("stored account", active?: true, session_version: 1, token_claims: {
      sub: "uuid-7", session_version: 1, role: "teacher", roles: ["teacher"], teacher_id: 3,
      must_change_password: false, scopes: { faculty_ids: [], kafedra_ids: [] }, permission_grants: []
    })

    Class.new do
      # Minimal Hanami::Action-like callback registry
      class << self
        def before_hooks
          @before_hooks ||= []
        end

        def after_hooks
          @after_hooks ||= []
        end

        def before(method_name)
          before_hooks << method_name
        end

        def after(method_name)
          after_hooks << method_name
        end
      end

      include APIGeteway::Auth::OptionalTokenAuthentication

      define_method(:token_codec) { codec }
      define_method(:load_account_record) { |_id| stored_account }

      # Stub halt so we can detect unexpected halts in tests
      def halt(status, body = nil)
        raise "UnexpectedHalt:#{status}:#{body}"
      end

      # Simulate action invocation: run before hooks, body, after hooks
      def call(request, response)
        self.class.before_hooks.each { |h| send(h, request, response) }
        # (action body intentionally empty — we only test auth behaviour)
        self.class.after_hooks.each  { |h| send(h, request, response) }
      end
    end
  end

  subject(:action) { action_class.new }

  let(:response) { double("response") }

  def fake_request(authorization: nil)
    env = {}
    env["HTTP_AUTHORIZATION"] = authorization if authorization
    double("request",
           env: env).tap do |req|
      allow(req).to receive(:get_header)
        .with("HTTP_AUTHORIZATION")
        .and_return(authorization.to_s)
    end
  end

  let(:valid_claims) do
    { sub: "uuid-7", session_version: 1, role: "teacher", teacher_id: 3,
      must_change_password: false, scopes: {} }
  end

  # -------------------------------------------------------------------------
  # Module wiring
  # -------------------------------------------------------------------------
  describe "self.included" do
    it "registers :authenticate_optional! as a before hook" do
      expect(action_class.before_hooks).to include(:authenticate_optional!)
    end

    it "registers :clear_current_account as an after hook" do
      expect(action_class.after_hooks).to include(:clear_current_account)
    end
  end

  # -------------------------------------------------------------------------
  # Missing Bearer token — anonymous request must proceed (no halt)
  # -------------------------------------------------------------------------
  describe "when the Authorization header is absent" do
    let(:request) { fake_request(authorization: nil) }

    it "does not halt" do
      expect { action.call(request, response) }.not_to raise_error
    end

    it "leaves current_account as nil after the before hook" do
      action_class.before_hooks.each { |h| action.send(h, request, response) }
      expect(action.current_account).to be_nil
    end
  end

  # -------------------------------------------------------------------------
  # Valid token — action enriched with account
  # -------------------------------------------------------------------------
  describe "when a valid Bearer token is provided" do
    let(:request) { fake_request(authorization: "Bearer valid.jwt.token") }

    before do
      allow(fake_codec).to receive(:decode).with("valid.jwt.token").and_return(valid_claims)
      Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil
    end

    after { Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil }

    it "does not halt" do
      expect { action.call(request, response) }.not_to raise_error
    end

    it "populates current_account after the before hook" do
      action_class.before_hooks.each { |h| action.send(h, request, response) }
      expect(action.current_account).to be_a(APIGeteway::Auth::CurrentAccount)
      expect(action.current_account.role).to eq("teacher")
    end

    it "stores the account in request.env" do
      action_class.before_hooks.each { |h| action.send(h, request, response) }
      expect(request.env["api_geteway.current_account"]).to be_a(APIGeteway::Auth::CurrentAccount)
    end
  end

  # -------------------------------------------------------------------------
  # Invalid / expired token — must also proceed (no halt), account nil
  # -------------------------------------------------------------------------
  describe "when the Bearer token is invalid or expired" do
    let(:request) { fake_request(authorization: "Bearer bad.jwt.token") }

    before do
      allow(fake_codec).to receive(:decode)
        .with("bad.jwt.token")
        .and_raise(APIGeteway::Auth::TokenCodec::Error, "signature invalid")
      Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil
    end

    after { Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil }

    it "does not halt" do
      expect { action.call(request, response) }.not_to raise_error
    end

    it "leaves current_account as nil after the before hook" do
      action_class.before_hooks.each { |h| action.send(h, request, response) }
      expect(action.current_account).to be_nil
    end
  end

  # -------------------------------------------------------------------------
  # After hook clears Thread-local (prevents leakage across pooled threads)
  # -------------------------------------------------------------------------
  describe "after hook — Thread-local cleanup" do
    after { Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil }

    it "clears Thread.current[CURRENT_ACCOUNT_KEY] after the full call cycle" do
      # Seed a stale account to simulate a previously-used thread
      Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] =
        APIGeteway::Auth::CurrentAccount.new(id: "stale", role: "super_admin")

      # Call with no token (anonymous)
      action.call(fake_request(authorization: nil), response)

      expect(Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY]).to be_nil
    end

    it "clears Thread.current even after a successful authentication" do
      allow(fake_codec).to receive(:decode).and_return(valid_claims)
      request = fake_request(authorization: "Bearer valid.jwt.token")

      action.call(request, response)

      expect(Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY]).to be_nil
    end
  end
end
