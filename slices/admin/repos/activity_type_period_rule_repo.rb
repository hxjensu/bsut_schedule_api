# frozen_string_literal: true

module Admin
  module Repos
    class ActivityTypePeriodRuleRepo < Admin::DB::Repo
      commands :create, delete: :by_pk

      def all
        activity_type_period_rules.combine(:activity_type)
          .order(:activity_type_id, :period_kind).to_a
      end

      def allowed?(activity_type_id:, period_kind:)
        activity_type_period_rules
          .where(activity_type_id: activity_type_id.to_i, period_kind: period_kind.to_s)
          .exist?
      end

      def replace!(rules)
        transaction do
          activity_type_period_rules.dataset.delete
          rules.each { |rule| create(writable(rule)) }
        end
        all
      end

      private

      def writable(attrs)
        {
          activity_type_id: attrs[:activity_type_id].to_i,
          period_kind: attrs[:period_kind].to_s
        }
      end
    end
  end
end
