# frozen_string_literal: true

module Admin
  module Relations
    class WeekdayTransfers < Admin::DB::Relation
      schema :weekday_transfers, infer: true
    end
  end
end
