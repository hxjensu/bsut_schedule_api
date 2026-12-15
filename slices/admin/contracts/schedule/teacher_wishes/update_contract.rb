# frozen_string_literal: true

module Admin
  module Contracts
    module Schedule
      module TeacherWishes
        class UpdateContract < Dry::Validation::Contract
          params do
            required(:id).filled(:string, format?: /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i)
            required(:teacher_schedule_wish).hash do
              required(:decision).filled(:string, included_in?: %w[approved rejected])
              required(:revision).filled(:integer, gteq?: 0)
            end
          end
        end
      end
    end
  end
end
