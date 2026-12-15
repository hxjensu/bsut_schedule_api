# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroups
      class AddSemesterContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:student_group_semester).hash do
            required(:semester_id).value(:integer)
            optional(:students_now).maybe(:integer)
            optional(:duration).maybe(:integer)
          end
        end
      end
    end
  end
end
