# frozen_string_literal: true

module Admin
  module Scheduling
    module Strategies
      # Abstract strategy interface for recommendation modes.
      # Current: PlacementStrategy (new event placement).
      # Future: MoveStrategy, RescheduleStrategy — same interface, different grid/constraints.
      class RecommendationStrategy
        # @param context [Values::RequirementContext]
        # @return [Array<Values::Recommendation>] ranked, best first
        def recommend(context)
          raise NotImplementedError, "#{self.class} must implement #recommend"
        end
      end
    end
  end
end
