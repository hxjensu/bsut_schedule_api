# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroups
      class CreateContract < Dry::Validation::Contract
        params do
          required(:student_group).hash do
            required(:speciality_id).value(:integer)
            required(:year_of_admission).value(:date)
            optional(:funding_basis).filled(:string, included_in?: %w[free paid])
          end
          optional(:auto_provision).maybe(:bool)
          optional(:students_now).maybe(:integer, gteq?: 0)
          optional(:semester_duration).maybe(:integer, gt?: 0)
        end
      end
    end
  end
end
