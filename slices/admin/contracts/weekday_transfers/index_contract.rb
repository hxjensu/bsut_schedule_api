# frozen_string_literal: true

module Admin
  module Contracts
    module WeekdayTransfers
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:page).maybe(:integer)
          optional(:per_page).maybe(:integer)
        end
      end
    end
  end
end
