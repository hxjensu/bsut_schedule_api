# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class NoticeContract < Dry::Validation::Contract
        params do
          required(:teacher_id).value(:integer, gt?: 0)
          required(:semester_id).value(:integer, gt?: 0)
          # Calendar period this notice covers. Each maps 1:1 onto a
          # student_group_semester_periods.period_kind / week_types.code.
          required(:period).value(included_in?: %w[semester lecture_week credit_week exam_session])
        end
      end
    end
  end
end
