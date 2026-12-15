# frozen_string_literal: true

module Admin
  module Contracts
    module AcademicTitles
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:academic_title).hash do
            optional(:name).filled(:string, max_size?: 50)
            optional(:short_name).maybe(:string, max_size?: 50)
          end
        end
      end
    end
  end
end
