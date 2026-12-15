# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      # Abstract base for all scheduling constraints.
      # Each constraint answers one axis of availability for a candidate Placement.
      #
      # #free?  -> Boolean   hard gate: false eliminates the cell immediately
      # #score  -> Float     soft preference 0.0..1.0 (only consulted if free? is true)
      # #key    -> Symbol    for explain/debug payload and logging
      class Constraint
        # @param placement [Values::Placement]
        # @param context   [Values::RequirementContext]
        # @return [Boolean]
        def free?(placement, context)
          raise NotImplementedError, "#{self.class} must implement #free?"
        end

        # @param placement [Values::Placement]
        # @param context   [Values::RequirementContext]
        # @return [Float] preference score 0.0..1.0 (1.0 = most preferred)
        def score(placement, context)
          1.0
        end

        # @return [Symbol]
        def key
          self.class.name.split("::").last.to_sym
        end
      end
    end
  end
end
