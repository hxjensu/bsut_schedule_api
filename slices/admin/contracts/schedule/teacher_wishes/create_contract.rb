# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module TeacherWishes
        class CreateContract < Dry::Validation::Contract
          params do
            required(:teacher_schedule_wish).hash do
              required(:teacher_id).filled(:integer, gt?: 0)
              required(:semester_id).filled(:integer, gt?: 0)
              required(:load_requirement_id).filled(:integer, gt?: 0)
              required(:text).filled(:string, max_size?: 2000)
            end
          end
        end
      end
    end
  end
end
