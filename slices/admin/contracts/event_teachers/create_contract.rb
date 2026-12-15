# frozen_string_literal: true

module Admin
  module Contracts
    module EventTeachers
      class CreateContract < Dry::Validation::Contract
        params do
          required(:event_teacher).hash do
            required(:event_id).value(:integer)
            required(:teacher_on_kafedra_id).value(:integer)
          end
        end
      end
    end
  end
end
