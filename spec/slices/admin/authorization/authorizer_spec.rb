# frozen_string_literal: true

require_relative "../../../../lib/api_geteway/auth/current_account"
require_relative "../../../../slices/admin/authorization/policy"
require_relative "../../../../slices/admin/authorization/owner"

# Minimal Deps stub that simulates dry-auto_inject's keyword-arg constructor generation.
# Maps e.g. `Deps[resolver: "authorization.scope_resolver"]` →
#   attr_reader :resolver  +  def initialize(resolver: nil)
module Deps
  def self.[](*args)
    mapping = args.last.is_a?(Hash) ? args.pop : {}
    args.each { |k| mapping[k.to_s.split(".").last.to_sym] = k }
    names = mapping.keys

    Module.new do
      names.each { |n| attr_reader n }
      define_method(:initialize) { |**kw| names.each { |n| instance_variable_set(:"@#{n}", kw[n]) } }
    end
  end
end

require_relative "../../../../slices/admin/authorization/authorizer"

RSpec.describe Admin::Authorization::Authorizer do
  # ---------------------------------------------------------------------------
  # Helpers — build accounts and fake owners without hitting the DB
  # ---------------------------------------------------------------------------
  let(:resolver) { instance_double("Admin::Authorization::ScopeResolver") }
  subject(:authorizer) { described_class.new(resolver: resolver) }

  before do
    # Multi-owner resolution is optional for single-owner actions. Keep the
    # historical owner fixtures explicit while allowing dedicated tests below
    # to supply per-row group ownership.
    allow(resolver).to receive(:multi_owner_groups).and_return(nil)
    allow(resolver).to receive(:reassignment_owners).and_return(nil)
    allow(resolver).to receive(:owners_from_params).and_return([])
  end

  def account(role:, faculty_ids: [], kafedra_ids: [], teacher_id: nil, permission_grants: [])
    APIGeteway::Auth::CurrentAccount.new(
      id: "uuid-test",
      role: role,
      faculty_ids: faculty_ids,
      kafedra_ids: kafedra_ids,
      teacher_id: teacher_id,
      permission_grants: permission_grants
    )
  end

  def owner(faculty_id: nil, kafedra_id: nil)
    Admin::Authorization::Owner.new(faculty_id: faculty_id, kafedra_id: kafedra_id)
  end

  def allow_read = authorizer.authorize!(account(role: "super_admin"), resource: "anything", action: :read)

  # -----------------------------------------------------------------------
  # super_admin short-circuit
  # -----------------------------------------------------------------------
  describe "super_admin short-circuit" do
    it "always passes regardless of resource or action" do
      sa = account(role: "super_admin")
      expect { authorizer.authorize!(sa, resource: "kafedras", action: :read) }.not_to raise_error
      expect { authorizer.authorize!(sa, resource: "kafedras", action: :create) }.not_to raise_error
      expect { authorizer.authorize!(sa, resource: "kafedras", action: :delete) }.not_to raise_error
    end
  end

  # -----------------------------------------------------------------------
  # Admin reads — scoped operational records and shared read-only catalog access.
  # -----------------------------------------------------------------------
  describe "admin roles — read" do
    %w[faculty_admin kafedra_admin].each do |role|
      it "denies #{role} an unscoped teacher index" do
        allow(resolver).to receive(:owners_for).and_return([])
        allow(resolver).to receive(:owners_from_params).and_return([])
        acc = account(role: role)
        expect { authorizer.authorize!(acc, resource: "teachers", action: :read) }.to raise_error(Admin::Authorization::Forbidden)
      end
    end

    it "allows scoped admins to read teacher records only in their own area" do
      allow(resolver).to receive(:owners_for).with("teachers", 8).and_return([owner(faculty_id: 2, kafedra_id: 10)])
      allow(resolver).to receive(:owners_for).with("teachers", 9).and_return([owner(faculty_id: 9, kafedra_id: 99)])
      faculty = account(role: "faculty_admin", faculty_ids: [2])
      kafedra = account(role: "kafedra_admin", kafedra_ids: [10])
      expect { authorizer.authorize!(faculty, resource: "teachers", action: :read, id: 8) }.not_to raise_error
      expect { authorizer.authorize!(kafedra, resource: "teachers", action: :read, id: 8) }.not_to raise_error
      expect { authorizer.authorize!(kafedra, resource: "teachers", action: :read, id: 9) }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "allows access to a shared teacher record when one membership is in the admin's area" do
      allow(resolver).to receive(:owners_for).with("teachers", 18).and_return([
        owner(faculty_id: 2, kafedra_id: 10), owner(faculty_id: 9, kafedra_id: 99)
      ])
      kafedra = account(role: "kafedra_admin", kafedra_ids: [10])
      expect { authorizer.authorize!(kafedra, resource: "teachers", action: :read, id: 18) }.not_to raise_error
    end

    it "keeps the university group list readable to kafedra admins for workload setup" do
      expect { authorizer.authorize!(account(role: "kafedra_admin", kafedra_ids: [10]), resource: "student_groups", action: :read) }.not_to raise_error
    end

    it "does not let faculty admins review teacher wishes" do
      expect { authorizer.authorize!(account(role: "faculty_admin", faculty_ids: [2]), resource: "teacher_schedule_wishes", action: :read) }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "allows scheduler to review teacher wishes" do
      expect { authorizer.authorize!(account(role: "scheduler"), resource: "teacher_schedule_wishes", action: :read) }.not_to raise_error
    end

    it "allows scheduler university-wide planning reads" do
      expect { authorizer.authorize!(account(role: "scheduler"), resource: "teachers", action: :read) }.not_to raise_error
    end

    it "lets a reference manager with an explicit grant read public catalogs" do
      manager = account(role: "student", permission_grants: [
        { permission: "references.manage", scope_type: "university", scope_id: 0 }
      ])
      expect { authorizer.authorize!(manager, resource: "rooms", action: :read) }.not_to raise_error
      expect { authorizer.authorize!(manager, resource: "teachers", action: :read) }.to raise_error(Admin::Authorization::Forbidden)
    end
  end

  # -----------------------------------------------------------------------
  # teacher role — reads
  # -----------------------------------------------------------------------
  describe "teacher role — read" do
    let(:teacher) { account(role: "teacher", teacher_id: 42) }

    it "raises Forbidden when accessing a non-me admin resource" do
      expect {
        authorizer.authorize!(teacher, resource: "teachers", action: :read)
      }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "raises Forbidden for kafedras read" do
      expect {
        authorizer.authorize!(teacher, resource: "kafedras", action: :read)
      }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "passes for whitelisted self-service resource 'me'" do
      expect {
        authorizer.authorize!(teacher, resource: "me", action: :read)
      }.not_to raise_error
    end

    it "passes for 'me_kafedras' self-service resource" do
      expect {
        authorizer.authorize!(teacher, resource: "me_kafedras", action: :read)
      }.not_to raise_error
    end

    it "passes for 'me_load' self-service resource" do
      expect {
        authorizer.authorize!(teacher, resource: "me_load", action: :read)
      }.not_to raise_error
    end

    it "passes for 'me_schedule' self-service resource" do
      expect {
        authorizer.authorize!(teacher, resource: "me_schedule", action: :read)
      }.not_to raise_error
    end
  end

  # -----------------------------------------------------------------------
  # teacher role — writes always forbidden
  # -----------------------------------------------------------------------
  describe "teacher role — write" do
    let(:teacher) { account(role: "teacher", teacher_id: 42) }

    it "raises Forbidden on create" do
      expect {
        authorizer.authorize!(teacher, resource: "teachers", action: :create)
      }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "raises Forbidden on update" do
      expect {
        authorizer.authorize!(teacher, resource: "teachers", action: :update)
      }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "raises Forbidden on delete" do
      expect {
        authorizer.authorize!(teacher, resource: "teachers", action: :delete)
      }.to raise_error(Admin::Authorization::Forbidden)
    end
  end

  # -----------------------------------------------------------------------
  # student role — like teacher: self-service only
  # -----------------------------------------------------------------------
  describe "student role — read" do
    let(:student) { account(role: "student") }

    it "raises Forbidden for non-me resources" do
      expect {
        authorizer.authorize!(student, resource: "teachers", action: :read)
      }.to raise_error(Admin::Authorization::Forbidden)
    end

    it "passes for me resource" do
      expect {
        authorizer.authorize!(student, resource: "me", action: :read)
      }.not_to raise_error
    end
  end

  # -----------------------------------------------------------------------
  # kafedra_admin — write authority
  # -----------------------------------------------------------------------
  describe "kafedra_admin writes" do
    let(:kaf_admin) { account(role: "kafedra_admin", kafedra_ids: [10]) }
    let(:in_scope)  { [owner(faculty_id: 2, kafedra_id: 10)] }
    let(:out_scope) { [owner(faculty_id: 2, kafedra_id: 99)] }

    describe "study_load_requirements" do
      it "can UPDATE a load requirement within own kafedra scope" do
        allow(resolver).to receive(:owners_for).with("study_load_requirements", 1).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements",
                                action: :update, id: 1)
        }.not_to raise_error
      end

      it "can CREATE a load requirement owned by own kafedra" do
        allow(resolver).to receive(:owners_from_params).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements",
                                action: :create, params: { stream_id: 1 })
        }.not_to raise_error
      end

      it "can DELETE a load requirement owned by own kafedra" do
        allow(resolver).to receive(:owners_for).with("study_load_requirements", 5).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements",
                                action: :delete, id: 5)
        }.not_to raise_error
      end

      it "cannot UPDATE a load requirement outside own scope" do
        allow(resolver).to receive(:owners_for).with("study_load_requirements", 2).and_return(out_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements",
                                action: :update, id: 2)
        }.to raise_error(Admin::Authorization::Forbidden)
      end

      it "checks every independently owned row in a multi-owner write" do
        allow(resolver).to receive(:multi_owner_groups).and_return([in_scope, out_scope])
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements", action: :update, id: 1)
        }.to raise_error(Admin::Authorization::Forbidden)
      end

      it "allows a multi-owner write when each affected row is in scope" do
        allow(resolver).to receive(:multi_owner_groups).and_return([in_scope, in_scope])
        expect {
          authorizer.authorize!(kaf_admin, resource: "study_load_requirements", action: :update, id: 1)
        }.not_to raise_error
      end
    end

    describe "teachers" do
      it "can UPDATE a teacher within own kafedra scope" do
        allow(resolver).to receive(:owners_for).with("teachers", 7).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "teachers", action: :update, id: 7)
        }.not_to raise_error
      end

      it "can create a teacher with a membership in own kafedra" do
        allow(resolver).to receive(:multi_owner_groups).and_return([in_scope])
        expect {
          authorizer.authorize!(kaf_admin, resource: "teachers", action: :create,
                                params: { kafedra_assignments: [{ kafedra_id: 10 }] })
        }.not_to raise_error
      end

      it "cannot create an unassigned teacher profile" do
        allow(resolver).to receive(:multi_owner_groups).and_return([[]])
        expect {
          authorizer.authorize!(kaf_admin, resource: "teachers", action: :create, params: {})
        }.to raise_error(Admin::Authorization::Forbidden)
      end

      it "cannot DELETE a teacher (FACULTY tier)" do
        allow(resolver).to receive(:owners_for).with("teachers", 7).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "teachers", action: :delete, id: 7)
        }.to raise_error(Admin::Authorization::Forbidden)
      end
    end

    describe "assignment_room_references" do
      it "can CREATE an assignment room reference within kafedra scope" do
        allow(resolver).to receive(:owners_from_params).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "assignment_room_references",
                                action: :create, params: {})
        }.not_to raise_error
      end

      it "can DELETE an assignment room reference within kafedra scope" do
        allow(resolver).to receive(:owners_for).with("assignment_room_references", 3).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "assignment_room_references",
                                action: :delete, id: 3)
        }.not_to raise_error
      end
    end

    describe "GLOBAL-tier resources" do
      it "is forbidden from writing to infrastructure resources" do
        allow(resolver).to receive(:owners_from_params).and_return([])
        expect {
          authorizer.authorize!(kaf_admin, resource: "rooms", action: :create, params: {})
        }.to raise_error(Admin::Authorization::Forbidden)
      end

      it "can separately assign an external teacher membership to its own load" do
        allow(resolver).to receive(:owners_from_params).and_return(in_scope)
        expect {
          authorizer.authorize!(kaf_admin, resource: "teaching_assignments", action: :create,
                                params: { teaching_assignment: { load_requirement_id: 4, teacher_on_kafedra_id: 99 } })
        }.not_to raise_error
      end

      it "cannot edit organizational groups with the global reference grant" do
        manager = account(role: "student", permission_grants: [
          { permission: "references.manage", scope_type: "university", scope_id: 0 }
        ])
        expect { authorizer.authorize!(manager, resource: "student_groups", action: :update, id: 10) }
          .to raise_error(Admin::Authorization::Forbidden)
      end

      it "can edit a static reference with the global reference grant" do
        manager = account(role: "student", permission_grants: [
          { permission: "references.manage", scope_type: "university", scope_id: 0 }
        ])
        expect { authorizer.authorize!(manager, resource: "rooms", action: :create, params: {}) }.not_to raise_error
      end

      it "lets the global reference manager maintain room availability constraints" do
        manager = account(role: "student", permission_grants: [
          { permission: "references.manage", scope_type: "university", scope_id: 0 }
        ])
        expect { authorizer.authorize!(manager, resource: "room_avialabilities", action: :create, params: {}) }.not_to raise_error
      end

      it "limits publication to the assigned faculty scope" do
        publisher = account(role: "student", permission_grants: [
          { permission: "schedule.publish", scope_type: "faculty", scope_id: 2 }
        ])
        allow(resolver).to receive(:publication_owner_groups).and_return([[owner(faculty_id: 2)]])
        expect { authorizer.authorize!(publisher, resource: "schedule_publication", action: :update, params: { id: "run-1" }) }.not_to raise_error
        allow(resolver).to receive(:publication_owner_groups).and_return([[owner(faculty_id: 9)]])
        expect { authorizer.authorize!(publisher, resource: "schedule_publication", action: :update, params: { id: "run-1" }) }
          .to raise_error(Admin::Authorization::Forbidden)
      end

      it "allows a shared proposal row when at least one owner is in the grant scope" do
        publisher = account(role: "student", permission_grants: [
          { permission: "schedule.publish", scope_type: "faculty", scope_id: 2 }
        ])
        allow(resolver).to receive(:publication_owner_groups).and_return([[
          owner(faculty_id: 2), owner(faculty_id: 9)
        ]])
        expect { authorizer.authorize!(publisher, resource: "schedule_publication", action: :update, params: { id: "run-1" }) }.not_to raise_error
      end

      it "allows a publisher to inspect only schedule rows in the grant scope" do
        publisher = account(role: "student", permission_grants: [
          { permission: "schedule.publish", scope_type: "faculty", scope_id: 2 }
        ])
        allow(resolver).to receive(:owners_for).with("schedule_events", 11).and_return([owner(faculty_id: 2)])
        allow(resolver).to receive(:owners_for).with("schedule_events", 12).and_return([owner(faculty_id: 9)])
        expect { authorizer.authorize!(publisher, resource: "schedule_events", action: :read, id: 11) }.not_to raise_error
        expect { authorizer.authorize!(publisher, resource: "schedule_events", action: :read, id: 12) }
          .to raise_error(Admin::Authorization::Forbidden)
      end

      it "does not let a multi-group read filter leak rows outside the grant scope" do
        publisher = account(role: "student", permission_grants: [
          { permission: "schedule.publish", scope_type: "faculty", scope_id: 2 }
        ])
        allow(resolver).to receive(:owners_for).with("student_groups", 1).and_return([owner(faculty_id: 2)])
        allow(resolver).to receive(:owners_for).with("student_groups", 2).and_return([owner(faculty_id: 9)])
        expect {
          authorizer.authorize!(publisher, resource: "schedule_events", action: :read, params: { group_ids: [1, 2] })
        }.to raise_error(Admin::Authorization::Forbidden)
      end
    end
  end

  # -----------------------------------------------------------------------
  # faculty_admin — write authority
  # -----------------------------------------------------------------------
  describe "faculty_admin writes" do
    let(:fac_admin) { account(role: "faculty_admin", faculty_ids: [2]) }
    let(:in_scope)  { [owner(faculty_id: 2, kafedra_id: 10)] }
    let(:out_scope) { [owner(faculty_id: 9, kafedra_id: 10)] }

    it "can CREATE a study_load_requirement (FACULTY tier)" do
      allow(resolver).to receive(:owners_from_params).and_return(in_scope)
      expect {
        authorizer.authorize!(fac_admin, resource: "study_load_requirements",
                              action: :create, params: {})
      }.not_to raise_error
    end

    it "can DELETE a study_load_requirement (FACULTY tier)" do
      allow(resolver).to receive(:owners_for).with("study_load_requirements", 1).and_return(in_scope)
      expect {
        authorizer.authorize!(fac_admin, resource: "study_load_requirements",
                              action: :delete, id: 1)
      }.not_to raise_error
    end

    it "can UPDATE a teacher (KAFEDRA tier, faculty_admin governs all sub-kafedras)" do
      allow(resolver).to receive(:owners_for).with("teachers", 3).and_return(in_scope)
      expect {
        authorizer.authorize!(fac_admin, resource: "teachers", action: :update, id: 3)
      }.not_to raise_error
    end

    it "cannot write to resources outside own faculty scope" do
      allow(resolver).to receive(:owners_from_params).and_return(out_scope)
      expect {
        authorizer.authorize!(fac_admin, resource: "kafedras", action: :create, params: {})
      }.to raise_error(Admin::Authorization::Forbidden)
    end
  end

  # -----------------------------------------------------------------------
  # scheduler — write authority on SCHEDULE tier
  # -----------------------------------------------------------------------
  describe "scheduler writes" do
    let(:sched) { account(role: "scheduler") }

    it "can CREATE a schedule_event (global scheduler access)" do
      allow(resolver).to receive(:owners_from_params).and_return([])
      expect {
        authorizer.authorize!(sched, resource: "schedule_events", action: :create, params: {})
      }.not_to raise_error
    end

    it "cannot CREATE a curriculum_stream (FACULTY tier, scheduler has no faculty scope)" do
      allow(resolver).to receive(:owners_from_params).and_return([])
      expect {
        authorizer.authorize!(sched, resource: "curriculum_streams", action: :create, params: {})
      }.to raise_error(Admin::Authorization::Forbidden)
    end
  end
end
