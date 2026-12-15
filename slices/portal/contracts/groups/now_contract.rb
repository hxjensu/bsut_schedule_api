# frozen_string_literal: true

module Portal
  module Contracts
    module Groups
      class NowContract < Dry::Validation::Contract
        params do
          required(:group_semester_id).value(:integer, gt?: 0)
          optional(:datetime).value(:string)
        end
      end
    end
  end
end
