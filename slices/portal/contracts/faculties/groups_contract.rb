# frozen_string_literal: true

module Portal
  module Contracts
    module Faculties
      class GroupsContract < Dry::Validation::Contract
        params do
          required(:faculty_id).value(:integer, gt?: 0)
          optional(:date).value(:string, format?: /\A\d{4}-\d{2}-\d{2}\z/)
        end
      end
    end
  end
end
