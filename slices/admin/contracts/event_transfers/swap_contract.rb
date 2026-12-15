# frozen_string_literal: true

module Admin
  module Contracts
    module EventTransfers
      class SwapContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:swap).hash do
            required(:source_date).value(:date)
            required(:target_event_id).value(:integer)
            required(:target_date).value(:date)
            optional(:reason).maybe(:string)
          end
        end

        rule(:id, :swap) do
          if values[:swap] && values[:id] == values[:swap][:target_event_id] && values[:swap][:source_date] == values[:swap][:target_date]
            key(%i[swap target_event_id]).failure("cannot swap an occurrence with itself")
          end
        end
      end
    end
  end
end
