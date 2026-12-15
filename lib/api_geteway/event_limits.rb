# frozen_string_literal: true

module APIGeteway
  # How many teachers and rooms one class may carry, counting the primary of each.
  #
  # Neither event_teachers nor event_rooms has a cardinality constraint — both are
  # plain join tables — so this is a product rule, not a schema one. It is enforced
  # in the create actions rather than only in the UI, because those endpoints are a
  # public API surface: a UI-only guard is advisory, not a limit.
  #
  # The frontend mirrors these values in
  # apps/frontend/src/features/admin/schedule/OccurrenceEditor.tsx.
  module EventLimits
    MAX_TEACHERS = 2
    MAX_ROOMS    = 2
  end
end
