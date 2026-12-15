# frozen_string_literal: true

module Admin
  module Relations
    class EventConsumption < Admin::DB::Relation
      schema :event_consumptions, infer: true
    end
  end
end
