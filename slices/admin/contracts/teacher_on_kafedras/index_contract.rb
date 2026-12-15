# frozen_string_literal: true

module Admin
  module Contracts
    module TeacherOnKafedras
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
          optional(:kafedra_id).value(:integer, gt?: 0)
        end
      end
    end
  end
end
