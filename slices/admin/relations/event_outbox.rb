# frozen_string_literal: true

module Admin
  module Relations
    class EventOutbox < Admin::DB::Relation
      schema :event_outbox, infer: true
    end
  end
end
