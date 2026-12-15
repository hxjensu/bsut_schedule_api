# frozen_string_literal: true

module Admin
  module Contracts
    module Teachers
      class CreateContract < Dry::Validation::Contract
        params do
          required(:teacher).hash do
            required(:post_id).value(:integer)
            required(:academic_degree_id).value(:integer)
            required(:academic_title_id).value(:integer)
            required(:first_name).filled(:string)
            required(:middle_name).filled(:string)
            required(:last_name).filled(:string)
            optional(:sovmestitel).maybe(:integer)
          end

          # Optional: assign this teacher to one or more kafedras in the same call
          # instead of a separate POST /admin/teacher_on_kafedras per kafedra.
          optional(:kafedra_assignments).array(:hash) do
            required(:kafedra_id).value(:integer)
            optional(:pochasovoy).maybe(:integer)
          end
        end
      end
    end
  end
end
