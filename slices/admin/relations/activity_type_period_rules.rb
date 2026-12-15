# frozen_string_literal: true

module Admin
  module Relations
    class ActivityTypePeriodRules < Admin::DB::Relation
      schema :activity_type_period_rules, infer: true do
        associations do
          belongs_to :activity_type
        end
      end
    end
  end
end
