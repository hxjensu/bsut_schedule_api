# frozen_string_literal: true

module Admin
  module Scheduling
    # Computes a composite score for a Placement that passed all hard constraints.
    # Score range: 0.0..1.0 (higher = more preferred).
    # Scores are combined as a weighted average.
    class PlacementScorer
      DEFAULT_WEIGHTS = {
        TeacherAvailabilityConstraint:  0.0,  # hard gate; score not meaningful
        TeacherTimeWindowConstraint:    0.35, # teacher's preferred time window
        RoomAvailabilityConstraint:     0.20, # any free room (binary)
        GroupAvailabilityConstraint:    0.0,  # hard gate; score not meaningful
        PairingConstraint:              0.45  # pairing quality (paired > edge)
      }.freeze

      def initialize(weights: DEFAULT_WEIGHTS)
        @weights = weights
      end

      # @param placement   [Values::Placement]
      # @param context     [Values::RequirementContext]
      # @param constraints [Array<Constraints::Constraint>]
      # @return [Float]
      def call(placement, context, constraints)
        total_weight = 0.0
        weighted_sum = 0.0

        constraints.each do |constraint|
          w = @weights.fetch(constraint.class.name.split("::").last.to_sym, 0.0)
          next if w.zero?

          total_weight += w
          weighted_sum += w * constraint.score(placement, context)
        end

        total_weight.zero? ? 0.5 : (weighted_sum / total_weight).round(4)
      end
    end
  end
end
