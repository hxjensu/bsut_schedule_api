# frozen_string_literal: true

module Admin
  module Scheduling
    module Constraints
      class TeacherTimeWindowConstraint < Constraint
        # @param ttc_rows [Array<Hash>] preloaded teacher_time_constraints rows for
        #   all teachers in this recommendation, keyed by teacher_id.
        #   Shape: [{ teacher_id:, time_slot_id:, week_type_id:, day_of_week:, is_available: }]
        def initialize(ttc_rows:, both_week_type_id: nil)
          @both_week_type_id = both_week_type_id
          # Index: { teacher_id => { [time_slot_id, week_type_id, day_of_week] => is_available } }
          @index = ttc_rows.each_with_object({}) do |row, idx|
            row = row.respond_to?(:to_h) ? row.to_h : row
            tid = row[:teacher_id]
            idx[tid] ||= {}
            idx[tid][[row[:time_slot_id], row[:week_type_id], row[:day_of_week]]] = row[:is_available]
          end
        end

        def free?(placement, context)
          context.teacher_ids.all? do |teacher_id|
            lookup(teacher_id, placement) != false
          end
        end

        def score(placement, context)
          # Average availability signal across all teachers:
          # explicit true=1.0, no-row=0.5, but free? already filtered out false
          scores = context.teacher_ids.map do |teacher_id|
            lookup(teacher_id, placement).nil? ? 0.5 : 1.0
          end
          scores.sum.to_f / scores.size
        end

        private

        # @return [true|false|nil]  true=explicit available, false=explicit unavailable, nil=no row
        def lookup(teacher_id, placement)
          teacher_index = @index[teacher_id] || {}
          exact = teacher_index[[placement.time_slot_id, placement.week_type_id, placement.day_of_week]]
          return exact if @both_week_type_id.nil? || placement.week_type_id == @both_week_type_id

          every_week = teacher_index[[placement.time_slot_id, @both_week_type_id, placement.day_of_week]]
          return false if exact == false || every_week == false

          exact.nil? ? every_week : exact
        end
      end
    end
  end
end
