# frozen_string_literal: true

module Admin
  module Contracts
    module EventRooms
      class IndexContract < Dry::Validation::Contract
        params do
          required(:event_id).value(:integer)
        end
      end
    end
  end
end
