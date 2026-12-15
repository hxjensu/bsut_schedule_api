# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class ScheduleContract < Dry::Validation::Contract
        params do
          required(:teacher_id).value(:integer)
          optional(:semester_id).value(:integer)
          optional(:date).value(:date)
        end

        rule(:semester_id, :date) do
          if values[:semester_id].nil? && values[:date].nil?
            key(:semester_id).failure("is missing (provide semester_id or date)")
          end
        end
      end
    end
  end
end
