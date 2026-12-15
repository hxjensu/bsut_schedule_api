# frozen_string_literal: true

module Admin
  module Contracts
    module TeacherOnKafedras
      class CreateContract < Dry::Validation::Contract
        params do
          required(:teacher_on_kafedra).hash do
            required(:teacher_id).filled(:integer, gt?: 0)
            required(:kafedra_id).filled(:integer, gt?: 0)
            optional(:pochasovoy).maybe(:integer, included_in?: 0..1)
          end
        end
      end
    end
  end
end
