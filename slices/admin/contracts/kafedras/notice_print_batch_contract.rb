# frozen_string_literal: true

module Admin
  module Contracts
    module Kafedras
      class NoticePrintBatchContract < Dry::Validation::Contract
        params do
          required(:kafedra_id).value(:integer, gt?: 0)
          required(:notices_batch).hash do
            required(:semester_id).value(:integer, gt?: 0)
            required(:period_kind).filled(:string, included_in?: %w[lecture_week exam_session])
          end
        end
      end
    end
  end
end
