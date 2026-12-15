# frozen_string_literal: true

module Admin
  module Contracts
    module TeacherOnKafedras
      class UpdateContract < Dry::Validation::Contract
        params do
          required(:id).value(:integer)
          required(:teacher_on_kafedra).hash do
            optional(:teacher_id).value(:integer, gt?: 0)
            optional(:kafedra_id).value(:integer, gt?: 0)
            optional(:pochasovoy).maybe(:integer, included_in?: 0..1)
          end
        end
      end
    end
  end
end
