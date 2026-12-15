# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroups
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:faculty_id).value(:integer, gt?: 0)
          optional(:admission_date).value(:date)
          optional(:q).filled(:string, max_size?: 120)
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
        end
      end
    end
  end
end
