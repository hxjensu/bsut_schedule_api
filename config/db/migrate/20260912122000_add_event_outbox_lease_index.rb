# frozen_string_literal: true

ROM::SQL.migration do
  change do
    add_index :event_outbox, %i[status available_at locked_at],
              name: :event_outbox_claim_idx
  end
end
