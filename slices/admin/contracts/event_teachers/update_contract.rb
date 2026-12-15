# frozen_string_literal: true

module Admin
  module Contracts
    module EventTeachers
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:event_teacher).hash do
            optional(:event_id).maybe(:integer)
            optional(:teacher_on_kafedra_id).maybe(:integer)
          end
        end
      end
    end
  end
end
