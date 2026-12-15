# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/auth/current_account"

RSpec.describe APIGeteway::Auth::CurrentAccount do
  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------
  def build(role:, faculty_ids: [], kafedra_ids: [], teacher_id: nil,
            must_change_password: false, permission_grants: [])
    described_class.new(
      id: "uuid-1",
      role: role,
      faculty_ids: faculty_ids,
      kafedra_ids: kafedra_ids,
      teacher_id: teacher_id,
      must_change_password: must_change_password,
      permission_grants: permission_grants
    )
  end

  # ---------------------------------------------------------------------------
  # ROLES constant includes new roles
  # ---------------------------------------------------------------------------
  describe "ROLES" do
    it "includes teacher and student in addition to the four admin roles" do
      expect(described_class::ROLES).to include("teacher", "student")
    end
  end

  # ---------------------------------------------------------------------------
  # Role predicates
  # ---------------------------------------------------------------------------
  describe "#super_admin?" do
    it "returns true only for super_admin role" do
      expect(build(role: "super_admin").super_admin?).to be true
      expect(build(role: "teacher").super_admin?).to be false
    end
  end

  describe "#teacher?" do
    it "returns true when role is teacher" do
      expect(build(role: "teacher").teacher?).to be true
    end

    it "returns false for admin roles" do
      %w[super_admin faculty_admin kafedra_admin scheduler].each do |r|
        expect(build(role: r).teacher?).to be false
      end
    end
  end

  describe "#student?" do
    it "returns true when role is student" do
      expect(build(role: "student").student?).to be true
    end

    it "returns false for non-student roles" do
      expect(build(role: "teacher").student?).to be false
    end
  end

  describe "#admin?" do
    it "returns true for faculty_admin" do
      expect(build(role: "faculty_admin").admin?).to be true
    end

    it "returns true for kafedra_admin" do
      expect(build(role: "kafedra_admin").admin?).to be true
    end

    it "returns true for scheduler" do
      expect(build(role: "scheduler").admin?).to be true
    end

    it "returns false for super_admin (super_admin is handled separately)" do
      expect(build(role: "super_admin").admin?).to be false
    end

    it "returns false for teacher" do
      expect(build(role: "teacher").admin?).to be false
    end

    it "returns false for student" do
      expect(build(role: "student").admin?).to be false
    end
  end

  describe "#self_service?" do
    it "returns true for teacher" do
      expect(build(role: "teacher").self_service?).to be true
    end

    it "returns true for student" do
      expect(build(role: "student").self_service?).to be true
    end

    it "preserves self-service access when an additional permission is granted" do
      grants = [{ permission: "references.manage", scope_type: "university", scope_id: 0 }]
      expect(build(role: "student", permission_grants: grants).self_service?).to be true
    end

    it "returns false for all admin roles" do
      %w[super_admin faculty_admin kafedra_admin scheduler].each do |r|
        expect(build(role: r).self_service?).to be false
      end
    end
  end

  # ---------------------------------------------------------------------------
  # teacher_id attribute
  # ---------------------------------------------------------------------------
  describe "#teacher_id" do
    it "is nil by default" do
      expect(build(role: "super_admin").teacher_id).to be_nil
    end

    it "stores the provided teacher_id as an integer" do
      account = build(role: "teacher", teacher_id: 42)
      expect(account.teacher_id).to eq(42)
    end

    it "coerces a string teacher_id to integer" do
      account = build(role: "teacher", teacher_id: "7")
      expect(account.teacher_id).to eq(7)
    end
  end

  # ---------------------------------------------------------------------------
  # must_change_password attribute
  # ---------------------------------------------------------------------------
  describe "#must_change_password" do
    it "defaults to false" do
      expect(build(role: "teacher").must_change_password).to be false
    end

    it "stores true when set" do
      expect(build(role: "teacher", must_change_password: true).must_change_password).to be true
    end
  end

  # ---------------------------------------------------------------------------
  # .from_claims
  # ---------------------------------------------------------------------------
  describe ".from_claims" do
    it "builds a teacher account with teacher_id from claims" do
      claims = {
        sub: "uuid-99",
        role: "teacher",
        teacher_id: 5,
        must_change_password: false,
        scopes: { faculty_ids: [], kafedra_ids: [] }
      }
      account = described_class.from_claims(claims)
      expect(account.id).to eq("uuid-99")
      expect(account.role).to eq("teacher")
      expect(account.teacher_id).to eq(5)
      expect(account.must_change_password).to be false
    end

    it "populates must_change_password: true from claims" do
      claims = {
        sub: "uuid-1",
        role: "teacher",
        teacher_id: 3,
        must_change_password: true,
        scopes: { faculty_ids: [], kafedra_ids: [] }
      }
      account = described_class.from_claims(claims)
      expect(account.must_change_password).to be true
    end

    it "handles missing teacher_id gracefully (nil)" do
      claims = { sub: "uuid-1", role: "super_admin", scopes: {} }
      account = described_class.from_claims(claims)
      expect(account.teacher_id).to be_nil
    end
  end

  # ---------------------------------------------------------------------------
  # Immutability
  # ---------------------------------------------------------------------------
  it "is frozen after initialization" do
    expect(build(role: "teacher")).to be_frozen
  end
end
