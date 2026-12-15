# frozen_string_literal: true

module Admin
  module Relations
    class EventTransfers < Admin::DB::Relation
      schema :event_transfers, infer: true
    end
  end
end
