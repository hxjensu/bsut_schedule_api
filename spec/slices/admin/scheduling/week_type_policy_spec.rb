# frozen_string_literal: true

require_relative "../../../../slices/admin/scheduling/week_type_policy"

RSpec.describe Admin::Scheduling::WeekTypePolicy do
  subject(:policy) { described_class.new }

  describe "#call" do
    context "when remaining_hours is 1" do
      it "returns [:alternating] (only through-week strategy)" do
        expect(policy.call(remaining_hours: 1)).to eq([:alternating])
      end
    end

    context "when remaining_hours is 2" do
      it "returns [:both] (only every-week strategy)" do
        expect(policy.call(remaining_hours: 2)).to eq([:both])
      end
    end

    context "when remaining_hours is 3 (odd > 2)" do
      it "returns [:both, :alternating]" do
        expect(policy.call(remaining_hours: 3)).to eq([:both, :alternating])
      end
    end

    context "when remaining_hours is 4 (even > 2)" do
      it "returns [:both]" do
        expect(policy.call(remaining_hours: 4)).to eq([:both])
      end
    end

    context "when remaining_hours is 5 (odd > 2)" do
      it "returns [:both, :alternating]" do
        expect(policy.call(remaining_hours: 5)).to eq([:both, :alternating])
      end
    end

    context "when remaining_hours is 6 (even > 2)" do
      it "returns [:both]" do
        expect(policy.call(remaining_hours: 6)).to eq([:both])
      end
    end

    context "when remaining_hours is 7 (odd > 2)" do
      it "returns [:both, :alternating]" do
        expect(policy.call(remaining_hours: 7)).to eq([:both, :alternating])
      end
    end

    context "when requirement keyword is provided (extensibility hook)" do
      it "ignores requirement and still applies the same rules" do
        expect(policy.call(remaining_hours: 2, requirement: Object.new)).to eq([:both])
        expect(policy.call(remaining_hours: 1, requirement: "some_rule")).to eq([:alternating])
      end
    end
  end
end
