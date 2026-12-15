# frozen_string_literal: true

require "pathname"
require_relative "../../../../slices/admin/scheduling/hours_calculator"

RSpec.describe Admin::Scheduling::HoursCalculator do
  subject(:calculator) { described_class.new }

  describe "#call" do
    context "with only 'both' (every-week) events" do
      it "computes actual_hours as both_count * hours_per_event" do
        result = calculator.call(
          hours_per_event: 2,
          hours_assigned: 10,
          breakdown: { "both" => 3 }
        )
        expect(result[:actual_hours]).to eq(6)
        expect(result[:control_sum]).to eq(4)
      end
    end

    context "with only alternating events (even and odd)" do
      it "computes actual_hours as (even+odd) * (hours_per_event / 2)" do
        result = calculator.call(
          hours_per_event: 4,
          hours_assigned: 20,
          breakdown: { "even" => 3, "odd" => 2 }
        )
        # (3+2) * (4/2) = 5 * 2 = 10
        expect(result[:actual_hours]).to eq(10)
        expect(result[:control_sum]).to eq(10)
      end
    end

    context "with mixed both and alternating events" do
      it "sums both * hpe + alternating * (hpe/2)" do
        result = calculator.call(
          hours_per_event: 4,
          hours_assigned: 30,
          breakdown: { "both" => 2, "even" => 3, "odd" => 1 }
        )
        # 2*4 + (3+1)*(4/2) = 8 + 8 = 16
        expect(result[:actual_hours]).to eq(16)
        expect(result[:control_sum]).to eq(14)
      end
    end

    context "when hours_assigned is nil" do
      it "treats hours_assigned as 0, so control_sum = -actual_hours" do
        result = calculator.call(
          hours_per_event: 2,
          hours_assigned: nil,
          breakdown: { "both" => 3 }
        )
        expect(result[:actual_hours]).to eq(6)
        expect(result[:control_sum]).to eq(-6)
      end
    end

    context "when over-scheduled (actual_hours > hours_assigned)" do
      it "returns a negative control_sum" do
        result = calculator.call(
          hours_per_event: 2,
          hours_assigned: 4,
          breakdown: { "both" => 5 }
        )
        expect(result[:actual_hours]).to eq(10)
        expect(result[:control_sum]).to eq(-6)
      end
    end

    context "when hours_per_event is 1 (alternating contributes 0 each)" do
      it "alternating events contribute 0 hours due to integer division" do
        result = calculator.call(
          hours_per_event: 1,
          hours_assigned: 5,
          breakdown: { "both" => 2, "even" => 4, "odd" => 3 }
        )
        # 2*1 + (4+3)*(1/2) = 2 + 7*0 = 2
        expect(result[:actual_hours]).to eq(2)
        expect(result[:control_sum]).to eq(3)
      end
    end

    context "with an empty breakdown" do
      it "returns actual_hours 0 and control_sum equal to hours_assigned" do
        result = calculator.call(
          hours_per_event: 2,
          hours_assigned: 8,
          breakdown: {}
        )
        expect(result[:actual_hours]).to eq(0)
        expect(result[:control_sum]).to eq(8)
      end

      it "returns 0 for both when hours_assigned is also nil" do
        result = calculator.call(
          hours_per_event: 2,
          hours_assigned: nil,
          breakdown: {}
        )
        expect(result[:actual_hours]).to eq(0)
        expect(result[:control_sum]).to eq(0)
      end
    end
  end
end
