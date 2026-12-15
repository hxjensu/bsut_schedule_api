# frozen_string_literal: true

require_relative "../../../../../slices/admin/scheduling/values/placement"
require_relative "../../../../../slices/admin/scheduling/values/requirement_context"
require_relative "../../../../../slices/admin/scheduling/constraints/constraint"
require_relative "../../../../../slices/admin/scheduling/constraints/teacher_availability_constraint"
require_relative "../../../../../slices/admin/scheduling/constraints/teacher_time_window_constraint"
require_relative "../../../../../slices/admin/scheduling/constraints/room_availability_constraint"
require_relative "../../../../../slices/admin/scheduling/constraints/group_availability_constraint"
require_relative "../../../../../slices/admin/scheduling/constraints/pairing_constraint"

# ---------------------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------------------

require "set"

# Build a minimal Placement value object
def build_placement(day_of_week: 1, time_slot_id: 10, call_number: 3,
                    week_type_id: 1, week_type_code: "both", room_id: nil)
  Admin::Scheduling::Values::Placement.new(
    day_of_week:    day_of_week,
    time_slot_id:   time_slot_id,
    call_number:    call_number,
    week_type_id:   week_type_id,
    week_type_code: week_type_code,
    room_id:        room_id
  )
end

# Build a minimal RequirementContext value object.
# All Data.define members are required; defaults supplied here match the
# most common test scenario (whole-group scheduling, no siblings).
def build_context(
  semester_id: 1,
  teacher_on_kafedra_ids: [100],
  teacher_ids: [200],
  sibling_group_ids: [300],
  candidate_room_ids: [400],
  room_capacities: nil,
  reserved_room_slots: Set.new,
  required_capacity: 0,
  existing_events: [],
  subgroup_number: 0
)
  Admin::Scheduling::Values::RequirementContext.new(
    requirement:                             double("requirement"),
    semester_id:                             semester_id,
    stream:                                  double("stream"),
    sibling_group_ids:                       sibling_group_ids,
    teacher_on_kafedra_ids:                  teacher_on_kafedra_ids,
    teacher_ids:                             teacher_ids,
    candidate_room_ids:                      candidate_room_ids,
    room_capacities:                         room_capacities || candidate_room_ids.to_h { |id| [id, nil] },
    reserved_room_slots:                     reserved_room_slots,
    required_capacity:                       required_capacity,
    remaining_hours:                         2,
    existing_events:                         existing_events,
    ttc_rows:                                [],
    sibling_group_semester_ids_for_context:  [],
    load_requirement_ids_for_context:        [1],
    subgroup_number:                         subgroup_number
  )
end

# ---------------------------------------------------------------------------
# 1. TeacherAvailabilityConstraint
# ---------------------------------------------------------------------------

RSpec.describe Admin::Scheduling::Constraints::TeacherAvailabilityConstraint do
  let(:teachers_rel) { double("teachers_relation") }
  subject(:constraint) { described_class.new(teachers_relation: teachers_rel) }

  let(:placement) { build_placement }
  let(:context)   { build_context(teacher_on_kafedra_ids: [100, 101], semester_id: 5) }

  describe "#free?" do
    it "returns true when has_occupied? is false for all teachers" do
      allow(teachers_rel).to receive(:has_occupied?).and_return(false)
      expect(constraint.free?(placement, context)).to be true
    end

    it "returns false when has_occupied? is true for any teacher" do
      allow(teachers_rel).to receive(:has_occupied?).with(hash_including(teacher_on_kafedra_id: 100)).and_return(false)
      allow(teachers_rel).to receive(:has_occupied?).with(hash_including(teacher_on_kafedra_id: 101)).and_return(true)
      expect(constraint.free?(placement, context)).to be false
    end

    it "short-circuits on the first occupied teacher" do
      allow(teachers_rel).to receive(:has_occupied?).with(hash_including(teacher_on_kafedra_id: 100)).and_return(true)
      # 101 should never be queried when 100 is already occupied
      expect(teachers_rel).not_to receive(:has_occupied?).with(hash_including(teacher_on_kafedra_id: 101))
      expect(constraint.free?(placement, context)).to be false
    end

    it "passes correct keyword arguments to has_occupied?" do
      expect(teachers_rel).to receive(:has_occupied?).with(
        teacher_on_kafedra_id: 100,
        week_type_id:          placement.week_type_id,
        day_of_week:           placement.day_of_week,
        time_slot_id:          placement.time_slot_id,
        semester_id:           5
      ).and_return(false)
      expect(teachers_rel).to receive(:has_occupied?).with(
        teacher_on_kafedra_id: 101,
        week_type_id:          placement.week_type_id,
        day_of_week:           placement.day_of_week,
        time_slot_id:          placement.time_slot_id,
        semester_id:           5
      ).and_return(false)
      constraint.free?(placement, context)
    end
  end

  describe "#score" do
    it "always returns 1.0" do
      expect(constraint.score(placement, context)).to eq(1.0)
    end
  end

  describe "#key" do
    it "returns the class name as a symbol" do
      expect(constraint.key).to eq(:TeacherAvailabilityConstraint)
    end
  end
end

# ---------------------------------------------------------------------------
# 2. TeacherTimeWindowConstraint
# ---------------------------------------------------------------------------

RSpec.describe Admin::Scheduling::Constraints::TeacherTimeWindowConstraint do
  # Placement with specific slot coordinates for lookup
  let(:placement) { build_placement(time_slot_id: 10, week_type_id: 2, day_of_week: 3) }

  def ttc_row(teacher_id:, is_available:)
    { teacher_id: teacher_id, time_slot_id: 10, week_type_id: 2, day_of_week: 3, is_available: is_available }
  end

  describe "#free? and #score — single teacher" do
    context "when teacher has explicit is_available: true" do
      let(:context)    { build_context(teacher_ids: [200]) }
      subject(:constraint) do
        described_class.new(ttc_rows: [ttc_row(teacher_id: 200, is_available: true)])
      end

      it "free? returns true" do
        expect(constraint.free?(placement, context)).to be true
      end

      it "score returns 1.0" do
        expect(constraint.score(placement, context)).to eq(1.0)
      end
    end

    context "when teacher has explicit is_available: false" do
      let(:context)    { build_context(teacher_ids: [200]) }
      subject(:constraint) do
        described_class.new(ttc_rows: [ttc_row(teacher_id: 200, is_available: false)])
      end

      it "free? returns false" do
        expect(constraint.free?(placement, context)).to be false
      end
    end

    context "when no constraint row exists (opt-in model)" do
      let(:context)    { build_context(teacher_ids: [200]) }
      subject(:constraint) { described_class.new(ttc_rows: []) }

      it "free? returns true" do
        expect(constraint.free?(placement, context)).to be true
      end

      it "score returns 0.5" do
        expect(constraint.score(placement, context)).to eq(0.5)
      end
    end
  end

  describe "#score — multiple teachers" do
    context "one teacher with no row, one with explicit true" do
      let(:context) { build_context(teacher_ids: [200, 201]) }
      subject(:constraint) do
        described_class.new(ttc_rows: [ttc_row(teacher_id: 201, is_available: true)])
        # teacher 200 has no row → nil → 0.5
        # teacher 201 has true  → 1.0
        # average = (0.5 + 1.0) / 2 = 0.75
      end

      it "free? is true (no false rows)" do
        expect(constraint.free?(placement, context)).to be true
      end

      it "score is 0.75" do
        expect(constraint.score(placement, context)).to eq(0.75)
      end
    end

    context "one teacher false blocks the cell even if another is available" do
      let(:context) { build_context(teacher_ids: [200, 201]) }
      subject(:constraint) do
        described_class.new(ttc_rows: [
          ttc_row(teacher_id: 200, is_available: false),
          ttc_row(teacher_id: 201, is_available: true)
        ])
      end

      it "free? returns false" do
        expect(constraint.free?(placement, context)).to be false
      end
    end
  end
end

# ---------------------------------------------------------------------------
# 3. RoomAvailabilityConstraint
# ---------------------------------------------------------------------------

RSpec.describe Admin::Scheduling::Constraints::RoomAvailabilityConstraint do
  let(:rooms_rel)  { double("rooms_relation") }
  subject(:constraint) { described_class.new(rooms_relation: rooms_rel, week_type_code_by_id: { 1 => "both" }) }

  let(:placement) { build_placement(week_type_id: 1, day_of_week: 2, time_slot_id: 5) }
  let(:context)   { build_context(candidate_room_ids: [401, 402], semester_id: 3) }

  describe "#free?" do
    it "returns true when at least one room is unoccupied" do
      allow(rooms_rel).to receive(:has_occupied?).with(hash_including(room_id: 401)).and_return(true)
      allow(rooms_rel).to receive(:has_occupied?).with(hash_including(room_id: 402)).and_return(false)
      expect(constraint.free?(placement, context)).to be true
    end

    it "returns false when all rooms are occupied" do
      allow(rooms_rel).to receive(:has_occupied?).and_return(true)
      expect(constraint.free?(placement, context)).to be false
    end

    it "returns true when first room is unoccupied (stops early)" do
      allow(rooms_rel).to receive(:has_occupied?).with(hash_including(room_id: 401)).and_return(false)
      expect(rooms_rel).not_to receive(:has_occupied?).with(hash_including(room_id: 402))
      expect(constraint.free?(placement, context)).to be true
    end
  end

  describe "#select_room" do
    it "returns the first unoccupied room_id" do
      allow(rooms_rel).to receive(:has_occupied?).with(hash_including(room_id: 401)).and_return(true)
      allow(rooms_rel).to receive(:has_occupied?).with(hash_including(room_id: 402)).and_return(false)
      expect(constraint.select_room(placement, context)).to eq(402)
    end

    it "returns nil when all rooms are occupied" do
      allow(rooms_rel).to receive(:has_occupied?).and_return(true)
      expect(constraint.select_room(placement, context)).to be_nil
    end

    it "passes correct keyword arguments to has_occupied?" do
      expect(rooms_rel).to receive(:has_occupied?).with(
        room_id:      401,
        week_type_id: placement.week_type_id,
        day_of_week:  placement.day_of_week,
        time_slot_id: placement.time_slot_id,
        semester_id:  3
      ).and_return(false)
      constraint.select_room(placement, context)
    end

    it "skips rooms whose capacity is below the group size" do
      context = build_context(candidate_room_ids: [401], room_capacities: { 401 => 19 }, required_capacity: 20)
      expect(rooms_rel).not_to receive(:has_occupied?)

      expect(constraint.select_room(placement, context)).to be_nil
    end

    it "skips a room reserved for the candidate slot and week type" do
      context = build_context(
        candidate_room_ids: [401],
        reserved_room_slots: Set[[401, 2, 5, "both"]]
      )
      expect(rooms_rel).not_to receive(:has_occupied?)

      expect(constraint.select_room(placement, context)).to be_nil
    end
  end

  describe "#score" do
    it "always returns 1.0" do
      expect(constraint.score(placement, context)).to eq(1.0)
    end
  end
end

# ---------------------------------------------------------------------------
# 4. GroupAvailabilityConstraint
# ---------------------------------------------------------------------------

RSpec.describe Admin::Scheduling::Constraints::GroupAvailabilityConstraint do
  let(:sg_rel)     { double("student_groups_relation") }
  subject(:constraint) { described_class.new(student_groups_relation: sg_rel) }

  let(:placement) { build_placement(week_type_id: 1, day_of_week: 4, time_slot_id: 3) }
  let(:context)   { build_context(sibling_group_ids: [300, 301], semester_id: 7) }

  describe "#free?" do
    it "returns true when all groups are free" do
      allow(sg_rel).to receive(:has_occupied?).and_return(false)
      expect(constraint.free?(placement, context)).to be true
    end

    it "returns false when any group is occupied" do
      allow(sg_rel).to receive(:has_occupied?).with(hash_including(group_id: 300)).and_return(false)
      allow(sg_rel).to receive(:has_occupied?).with(hash_including(group_id: 301)).and_return(true)
      expect(constraint.free?(placement, context)).to be false
    end

    it "passes target_subgroup: 0 (whole-group) and correct keyword args" do
      expect(sg_rel).to receive(:has_occupied?).with(
        group_id:        300,
        week_type_id:    placement.week_type_id,
        day_of_week:     placement.day_of_week,
        time_slot_id:    placement.time_slot_id,
        target_subgroup: 0,
        semester_id:     7
      ).and_return(false)
      expect(sg_rel).to receive(:has_occupied?).with(
        group_id:        301,
        week_type_id:    placement.week_type_id,
        day_of_week:     placement.day_of_week,
        time_slot_id:    placement.time_slot_id,
        target_subgroup: 0,
        semester_id:     7
      ).and_return(false)
      constraint.free?(placement, context)
    end
  end

  # Lab sub-group splitting: context.subgroup_number drives the target_subgroup passed to
  # has_occupied? so sub-group 1 and 2 can share a slot (different rooms/teachers) without
  # blocking each other, but both still conflict with whole-group (0) events.
  describe "subgroup-aware availability" do
    let(:sg_rel_sub) { double("student_groups_relation") }
    subject(:constraint) { described_class.new(student_groups_relation: sg_rel_sub) }

    it "passes target_subgroup: 1 when scheduling sub-group 1" do
      ctx = build_context(sibling_group_ids: [300], semester_id: 7, subgroup_number: 1)
      expect(sg_rel_sub).to receive(:has_occupied?).with(
        hash_including(group_id: 300, target_subgroup: 1)
      ).and_return(false)
      expect(constraint.free?(placement, ctx)).to be true
    end

    it "passes target_subgroup: 2 when scheduling sub-group 2" do
      ctx = build_context(sibling_group_ids: [300], semester_id: 7, subgroup_number: 2)
      expect(sg_rel_sub).to receive(:has_occupied?).with(
        hash_including(group_id: 300, target_subgroup: 2)
      ).and_return(false)
      expect(constraint.free?(placement, ctx)).to be true
    end

    it "sub-group 1 does NOT block sub-group 2 at the same slot (different target_subgroup)" do
      # Sub-group 2 is scheduling. has_occupied? with target_subgroup: 2 finds no conflict
      # even though sub-group 1 has an event at the same slot (subgroup_number=1 ≠ target 2).
      # This is the DB-level logic; here we just verify the right target_subgroup is passed.
      ctx_sg2 = build_context(sibling_group_ids: [300], semester_id: 7, subgroup_number: 2)
      allow(sg_rel_sub).to receive(:has_occupied?).with(hash_including(target_subgroup: 2)).and_return(false)
      expect(constraint.free?(placement, ctx_sg2)).to be true
    end
  end
end

# ---------------------------------------------------------------------------
# 5. PairingConstraint
# ---------------------------------------------------------------------------

RSpec.describe Admin::Scheduling::Constraints::PairingConstraint do
  subject(:constraint) { described_class.new(max_call_number: 5) }

  # Helpers for alternating placements
  def even_placement(call_number: 3, day_of_week: 1, time_slot_id: 10)
    build_placement(week_type_code: "even", call_number: call_number,
                    day_of_week: day_of_week, time_slot_id: time_slot_id)
  end

  def odd_placement(call_number: 3, day_of_week: 1, time_slot_id: 10)
    build_placement(week_type_code: "odd", call_number: call_number,
                    day_of_week: day_of_week, time_slot_id: time_slot_id)
  end

  describe "week_type_code == 'both'" do
    let(:placement) { build_placement(week_type_code: "both", call_number: 3) }
    let(:context)   { build_context(existing_events: []) }

    it "free? always returns true" do
      expect(constraint.free?(placement, context)).to be true
    end

    it "score returns 1.0" do
      expect(constraint.score(placement, context)).to eq(1.0)
    end
  end

  describe "alternating placement with a paired opposite event" do
    let(:existing) do
      [{ day_of_week: 1, time_slot_id: 10, week_type_code: "odd", load_requirement_id: 99 }]
    end
    let(:placement) { even_placement(call_number: 3, day_of_week: 1, time_slot_id: 10) }
    let(:context)   { build_context(existing_events: existing) }

    it "free? returns true" do
      expect(constraint.free?(placement, context)).to be true
    end

    it "score returns 1.0" do
      expect(constraint.score(placement, context)).to eq(1.0)
    end
  end

  describe "alternating placement at day edge — call_number 1 (first pair)" do
    let(:placement) { even_placement(call_number: 1, day_of_week: 2, time_slot_id: 20) }
    let(:context)   { build_context(existing_events: []) }

    it "free? returns true" do
      expect(constraint.free?(placement, context)).to be true
    end

    it "score returns 0.7 (no pair)" do
      expect(constraint.score(placement, context)).to eq(0.7)
    end
  end

  describe "alternating placement at day edge — max call_number (last pair)" do
    let(:placement) { odd_placement(call_number: 5, day_of_week: 3, time_slot_id: 30) }
    let(:context)   { build_context(existing_events: []) }

    it "free? returns true" do
      expect(constraint.free?(placement, context)).to be true
    end

    it "score returns 0.7 (no pair)" do
      expect(constraint.score(placement, context)).to eq(0.7)
    end
  end

  describe "alternating mid-day placement without a pair" do
    let(:placement) { even_placement(call_number: 3, day_of_week: 1, time_slot_id: 10) }
    let(:context)   { build_context(existing_events: []) }

    it "free? returns false" do
      expect(constraint.free?(placement, context)).to be false
    end
  end

  describe "alternating mid-day placement with wrong day/slot in existing events" do
    let(:existing) do
      # Same slot but different day — should NOT count as a pair
      [{ day_of_week: 2, time_slot_id: 10, week_type_code: "odd", load_requirement_id: 99 }]
    end
    let(:placement) { even_placement(call_number: 3, day_of_week: 1, time_slot_id: 10) }
    let(:context)   { build_context(existing_events: existing) }

    it "free? returns false (day mismatch)" do
      expect(constraint.free?(placement, context)).to be false
    end
  end

  describe "alternating with a same-parity event (not a pair)" do
    let(:existing) do
      [{ day_of_week: 1, time_slot_id: 10, week_type_code: "even", load_requirement_id: 99 }]
    end
    let(:placement) { even_placement(call_number: 3, day_of_week: 1, time_slot_id: 10) }
    let(:context)   { build_context(existing_events: existing) }

    it "free? returns false (same parity, not opposite)" do
      expect(constraint.free?(placement, context)).to be false
    end
  end
end
