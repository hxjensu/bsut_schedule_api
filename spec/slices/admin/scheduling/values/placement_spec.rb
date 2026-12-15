# frozen_string_literal: true

require_relative "../../../../../slices/admin/scheduling/values/placement"

RSpec.describe Admin::Scheduling::Values::Placement do
  let(:attrs) do
    {
      day_of_week:    2,
      time_slot_id:   10,
      call_number:    3,
      week_type_id:   1,
      week_type_code: "both",
      room_id:        nil
    }
  end

  subject(:placement) { described_class.new(**attrs) }

  describe "field accessors" do
    it "exposes day_of_week" do
      expect(placement.day_of_week).to eq(2)
    end

    it "exposes time_slot_id" do
      expect(placement.time_slot_id).to eq(10)
    end

    it "exposes call_number" do
      expect(placement.call_number).to eq(3)
    end

    it "exposes week_type_id" do
      expect(placement.week_type_id).to eq(1)
    end

    it "exposes week_type_code" do
      expect(placement.week_type_code).to eq("both")
    end

    it "exposes room_id as nil when not set" do
      expect(placement.room_id).to be_nil
    end

    it "exposes room_id when set to an integer" do
      p = described_class.new(**attrs.merge(room_id: 42))
      expect(p.room_id).to eq(42)
    end
  end

  describe "immutability" do
    it "does not respond to room_id= setter" do
      expect(placement).not_to respond_to(:room_id=)
    end

    it "raises FrozenError when attempting to set an attribute via with-copy modification" do
      # Data.define objects are frozen; direct mutation via instance_variable_set raises FrozenError
      expect { placement.instance_variable_set(:@room_id, 99) }.to raise_error(FrozenError)
    end
  end

  describe "value equality" do
    it "two placements with identical fields are equal" do
      a = described_class.new(**attrs)
      b = described_class.new(**attrs)
      expect(a).to eq(b)
    end

    it "two placements differing in one field are not equal" do
      a = described_class.new(**attrs)
      b = described_class.new(**attrs.merge(day_of_week: 5))
      expect(a).not_to eq(b)
    end
  end

  describe "Data.define #with" do
    it "returns a new Placement with the updated field" do
      updated = placement.with(room_id: 7)
      expect(updated.room_id).to eq(7)
      expect(updated.day_of_week).to eq(placement.day_of_week)
    end

    it "does not mutate the original placement" do
      placement.with(room_id: 7)
      expect(placement.room_id).to be_nil
    end
  end
end
