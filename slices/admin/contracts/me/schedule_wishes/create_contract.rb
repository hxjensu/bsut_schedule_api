# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      module ScheduleWishes
        class CreateContract < Dry::Validation::Contract
          params do
            required(:schedule_wish).hash do
              required(:semester_id).filled(:integer, gt?: 0)
              required(:text).filled(:string, max_size?: 2000)
              optional(:load_requirement_ids).array(:integer)
            end
          end

          rule(:schedule_wish) do
            next unless value.key?(:load_requirement_ids)

            ids = value[:load_requirement_ids]
            unless ids.is_a?(Array) && ids.length.between?(1, 50) && ids.uniq.length == ids.length && ids.all?(&:positive?)
              key([:schedule_wish, :load_requirement_ids]).failure("must contain 1 to 50 distinct valid identifiers")
            end
          end
        end
      end
    end
  end
end
