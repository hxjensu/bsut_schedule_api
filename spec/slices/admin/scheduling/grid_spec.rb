# frozen_string_literal: true

require_relative "../../../../slices/admin/scheduling/grid"

RSpec.describe Admin::Scheduling::Grid do
  # Stub time_slot ROM objects using a simple Struct — no DB required.
  TimeSlotStub = Struct.new(:id, :call_number)

  let(:time_slots) do
    [
      TimeSlotStub.new(1, 1),
      TimeSlotStub.new(2, 2),
      TimeSlotStub.new(3, 3)
    ]
  end

  let(:week_type_ids) { { "both" => 1, "even" => 2 } }

  subject(:grid) { described_class.new(time_slots: time_slots, week_type_ids: week_type_ids) }

  describe "#cells" do
    it "generates 6 × 3 × 2 = 36 cells" do
      expect(grid.cells.size).to eq(36)
    end

    it "sets room_id to nil on every cell" do
      expect(grid.cells.map(&:room_id).uniq).to eq([nil])
    end

    it "covers all 6 days (1..6)" do
      expect(grid.cells.map(&:day_of_week).uniq.sort).to eq([1, 2, 3, 4, 5, 6])
    end

    it "covers all supplied time_slot ids" do
      expect(grid.cells.map(&:time_slot_id).uniq.sort).to eq([1, 2, 3])
    end

    it "covers all supplied week_type codes" do
      expect(grid.cells.map(&:week_type_code).uniq.sort).to eq(%w[both even])
    end

    it "maps call_number from the corresponding time_slot" do
      # For time_slot id=1 call_number=1, every cell with time_slot_id=1 should have call_number=1
      cells_for_slot_1 = grid.cells.select { |c| c.time_slot_id == 1 }
      expect(cells_for_slot_1.map(&:call_number).uniq).to eq([1])

      cells_for_slot_3 = grid.cells.select { |c| c.time_slot_id == 3 }
      expect(cells_for_slot_3.map(&:call_number).uniq).to eq([3])
    end

    it "returns Placement value objects" do
      expect(grid.cells).to all(be_a(Admin::Scheduling::Values::Placement))
    end
  end

  describe "targeted scan — target_day and target_slot_id" do
    it "returns only cells for the given day when target_day is set" do
      targeted = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids,
                                     target_day: 3)
      expect(targeted.cells.map(&:day_of_week).uniq).to eq([3])
      # 1 day × 3 slots × 2 week_types = 6 cells
      expect(targeted.cells.size).to eq(6)
    end

    it "returns only cells for the given slot when target_slot_id is set" do
      targeted = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids,
                                     target_slot_id: 2)
      expect(targeted.cells.map(&:time_slot_id).uniq).to eq([2])
      # 6 days × 1 slot × 2 week_types = 12 cells
      expect(targeted.cells.size).to eq(12)
    end

    it "returns ≤3 cells when both target_day and target_slot_id are set" do
      targeted = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids,
                                     target_day: 2, target_slot_id: 1)
      expect(targeted.cells.size).to eq(2)  # 1 day × 1 slot × 2 week_types
      expect(targeted.cells.map(&:day_of_week).uniq).to eq([2])
      expect(targeted.cells.map(&:time_slot_id).uniq).to eq([1])
    end

    it "returns empty when target_slot_id matches no time_slot" do
      targeted = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids,
                                     target_slot_id: 999)
      expect(targeted.cells).to be_empty
    end

    it "falls back to full-scan when target_day and target_slot_id are nil" do
      full = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids)
      targeted = described_class.new(time_slots: time_slots, week_type_ids: week_type_ids,
                                     target_day: nil, target_slot_id: nil)
      expect(targeted.cells.size).to eq(full.cells.size)
    end
  end

  describe "with a single week_type and single time_slot" do
    subject(:tiny_grid) do
      described_class.new(
        time_slots:    [TimeSlotStub.new(99, 5)],
        week_type_ids: { "odd" => 3 }
      )
    end

    it "generates exactly 6 cells (one per day)" do
      expect(tiny_grid.cells.size).to eq(6)
    end

    it "all cells have week_type_code 'odd'" do
      expect(tiny_grid.cells.map(&:week_type_code).uniq).to eq(["odd"])
    end

    it "all cells have call_number 5" do
      expect(tiny_grid.cells.map(&:call_number).uniq).to eq([5])
    end
  end
end
