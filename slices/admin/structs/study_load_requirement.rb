# frozen_string_literal: true

module Admin
  module Structs
    class StudyLoadRequirement < Admin::DB::Struct
      # Hours remaining to be scheduled.  Clamped at 0 — never goes negative
      # even if hours_assigned somehow exceeded the plan.
      def hours_remaining
        [(hours.to_i - hours_assigned.to_i), 0].max
      end

      # True when every planned hour has a teaching assignment.
      def fully_assigned? = hours_assigned.to_i >= hours.to_i

      # True when any scheduling work remains.
      def pending? = !fully_assigned?
    end
  end
end
