# frozen_string_literal: true

module Admin
  module Contracts
    module Holidays
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:page).maybe(:integer)
          optional(:per_page).maybe(:integer)
          optional(:from).maybe(:string)
          optional(:to).maybe(:string)
        end

        rule(:from, :to) do
          %i[from to].each do |date_key|
            next unless values.key?(date_key)
            next if values[date_key].nil? || values[date_key].match?(/\A\d{4}-\d{2}-\d{2}\z/)

            key(date_key).failure("must use YYYY-MM-DD")
          end
        end
      end
    end
  end
end
