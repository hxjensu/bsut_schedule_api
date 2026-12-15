# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroupSemesters
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:student_group_semester).hash do
            optional(:students_now).maybe(:integer, gteq?: 0)
            optional(:duration).maybe(:integer, gt?: 0)
          end
        end
      end
    end
  end
end
