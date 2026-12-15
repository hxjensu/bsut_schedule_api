# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class NoticePrintContract < Dry::Validation::Contract
        params do
          required(:teacher_id).value(:integer, gt?: 0)
          required(:semester_id).value(:integer, gt?: 0)
          required(:period_kind).filled(:string, included_in?: %w[lecture_week exam_session])
        end
      end
    end
  end
end
