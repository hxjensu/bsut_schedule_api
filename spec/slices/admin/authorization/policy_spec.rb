# frozen_string_literal: true

require_relative "../../../../slices/admin/authorization/policy"

RSpec.describe Admin::Authorization::Policy do
  describe ".tier_for" do
    # -------------------------------------------------------------------------
    # Tier constants are accessible
    # -------------------------------------------------------------------------
    it "exposes tier constants GLOBAL, FACULTY, KAFEDRA, SCHEDULE" do
      expect(described_class::GLOBAL).to eq(:global)
      expect(described_class::FACULTY).to eq(:faculty)
      expect(described_class::KAFEDRA).to eq(:kafedra)
      expect(described_class::SCHEDULE).to eq(:schedule)
    end

    # -------------------------------------------------------------------------
    # Default-deny: anything not in the matrix → :global
    # -------------------------------------------------------------------------
    it "returns :global for an unknown resource + any action (default-deny)" do
      expect(described_class.tier_for("unknown_thing", :create)).to eq(:global)
      expect(described_class.tier_for("unknown_thing", :update)).to eq(:global)
      expect(described_class.tier_for("unknown_thing", :delete)).to eq(:global)
    end

    it "returns :global for a known resource but an unknown action" do
      expect(described_class.tier_for("teachers", :publish)).to eq(:global)
    end

    # -------------------------------------------------------------------------
    # FACULTY-tier resources
    # -------------------------------------------------------------------------
    %w[kafedras specialities student_groups student_group_semesters].each do |resource|
      describe "#{resource} — FACULTY tier for all write actions" do
        it "returns :faculty for create" do
          expect(described_class.tier_for(resource, :create)).to eq(:faculty)
        end

        it "returns :faculty for update" do
          expect(described_class.tier_for(resource, :update)).to eq(:faculty)
        end

        it "returns :faculty for delete" do
          expect(described_class.tier_for(resource, :delete)).to eq(:faculty)
        end
      end
    end

    # -------------------------------------------------------------------------
    # teachers — mixed FACULTY (create/delete) + KAFEDRA (update)
    # -------------------------------------------------------------------------
    describe "teachers" do
      it "returns :kafedra for create when the new teacher is assigned inside scope" do
        expect(described_class.tier_for("teachers", :create)).to eq(:kafedra)
      end

      it "returns :kafedra for update (kafedra_admin may edit teachers in own scope)" do
        expect(described_class.tier_for("teachers", :update)).to eq(:kafedra)
      end

      it "returns :faculty for delete (only faculty_admin or super_admin can delete teachers)" do
        expect(described_class.tier_for("teachers", :delete)).to eq(:faculty)
      end
    end

    # -------------------------------------------------------------------------
    # teacher_on_kafedras — mixed FACULTY (create/delete) + KAFEDRA (update)
    # -------------------------------------------------------------------------
    describe "teacher_on_kafedras" do
      it "returns :kafedra for create inside the administrator's own area" do
        expect(described_class.tier_for("teacher_on_kafedras", :create)).to eq(:kafedra)
      end

      it "returns :kafedra for update" do
        expect(described_class.tier_for("teacher_on_kafedras", :update)).to eq(:kafedra)
      end

      it "returns :faculty for delete" do
        expect(described_class.tier_for("teacher_on_kafedras", :delete)).to eq(:faculty)
      end
    end

    # -------------------------------------------------------------------------
    # Load structures follow their owning kafedra for all mutations.
    # -------------------------------------------------------------------------
    %w[curriculum_streams study_load_requirements teaching_assignments].each do |resource|
      describe "#{resource} — KAFEDRA for all load mutations" do
        it "returns :kafedra for create" do
          expect(described_class.tier_for(resource, :create)).to eq(:kafedra)
        end

        it "returns :kafedra for update" do
          expect(described_class.tier_for(resource, :update)).to eq(:kafedra)
        end

        it "returns :kafedra for delete" do
          expect(described_class.tier_for(resource, :delete)).to eq(:kafedra)
        end
      end
    end

    # -------------------------------------------------------------------------
    # Room/constraint resources: all KAFEDRA
    # -------------------------------------------------------------------------
    %w[assignment_room_references teacher_time_constraints].each do |resource|
      describe "#{resource} — KAFEDRA for all write actions" do
        it "returns :kafedra for create" do
          expect(described_class.tier_for(resource, :create)).to eq(:kafedra)
        end

        it "returns :kafedra for update" do
          expect(described_class.tier_for(resource, :update)).to eq(:kafedra)
        end

        it "returns :kafedra for delete" do
          expect(described_class.tier_for(resource, :delete)).to eq(:kafedra)
        end
      end
    end

    # -------------------------------------------------------------------------
    # SCHEDULE-tier resources
    # -------------------------------------------------------------------------
    %w[schedule_events event_teachers schedule_recommendations].each do |resource|
      describe "#{resource} — SCHEDULE for all write actions" do
        it "returns :schedule for create" do
          expect(described_class.tier_for(resource, :create)).to eq(:schedule)
        end

        it "returns :schedule for update" do
          expect(described_class.tier_for(resource, :update)).to eq(:schedule)
        end

        it "returns :schedule for delete" do
          expect(described_class.tier_for(resource, :delete)).to eq(:schedule)
        end
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Legacy compat: WRITE_TIERS is removed — no constant with that name.
  # (Ensures nothing in old code paths silently falls back to it.)
  # ---------------------------------------------------------------------------
  it "does NOT expose WRITE_TIERS (the old flat hash)" do
    expect(described_class.const_defined?(:WRITE_TIERS)).to be false
  end

  it "exposes WRITE_MATRIX" do
    expect(described_class.const_defined?(:WRITE_MATRIX)).to be true
    expect(described_class::WRITE_MATRIX).to be_a(Hash)
    expect(described_class::WRITE_MATRIX).to be_frozen
  end
end
