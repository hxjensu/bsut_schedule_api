# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      class GroupRosterContract < Dry::Validation::Contract
        params do
          required(:semester_id).filled(:integer, gt?: 0)
          optional(:faculty_id).filled(:integer, gt?: 0)
          optional(:kafedra_id).filled(:integer, gt?: 0)
        end

        rule(:faculty_id, :kafedra_id) do
          key(:base).failure("Choose either faculty or department scope") if values[:faculty_id] && values[:kafedra_id]
        end
      end
    end
  end
end
