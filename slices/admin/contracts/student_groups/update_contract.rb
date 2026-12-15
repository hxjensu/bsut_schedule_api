# frozen_string_literal: true

module Admin
  module Contracts
    module StudentGroups
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:student_group).hash do
            optional(:funding_basis).filled(:string, included_in?: %w[free paid])
            optional(:speciality_id).maybe(:integer, gt?: 0)
            optional(:name).filled(:string)
            optional(:students_now).maybe(:integer, gteq?: 0)
            optional(:year_of_admission).maybe(:date)
            optional(:faculty_id).maybe(:integer)
          end
        end
      end
    end
  end
end
