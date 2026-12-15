# frozen_string_literal: true

module Admin
  module Scheduling
    # Maps remaining_hours to the set of week-type strategies the engine should try.
    # Injected into RecommendPlacements so callers can swap the policy (e.g. institution-specific rules).
    #
    # Returns an Array of Symbols from { :both, :alternating }.
    #
    # NOTE: `requirement.requires_consecutive_pairs` is intentionally not used here —
    # that flag constrains *slot adjacency* (double-period), not *week type*.
    # When requires_consecutive_pairs is wired to the Grid, update this policy if needed.
    class WeekTypePolicy
      # @param remaining_hours [Integer] hours_assigned - actual_hours (guaranteed > 0 by caller)
      # @param requirement     [Object, nil] reserved for future policy variants
      # @return [Array<Symbol>] ordered candidate strategies; earlier entries are preferred
      def call(remaining_hours:, requirement: nil)
        case remaining_hours
        when 1
          [:alternating]
        when 2
          [:both]
        else
          # remaining_hours > 2
          remaining_hours.odd? ? [:both, :alternating] : [:both]
        end
      end
    end
  end
end
