# frozen_string_literal: true

module Admin
  module Contracts
    module EventTransfers
      class AssignmentCandidatesContract < Dry::Validation::Contract
        params do
          required(:kind).filled(:string, included_in?: %w[teachers rooms])
          optional(:q).filled(:string)
          optional(:ids).array(:integer)
        end

        rule do
          if values.key?(:ids)
            ids = values[:ids]
            unless ids.is_a?(Array) && ids.length.between?(1, 2) && ids.uniq == ids &&
                   ids.all? { |id| id.is_a?(Integer) && id.positive? } && !values.key?(:q)
              key(:ids).failure("must contain one or two distinct valid identifiers")
            end
          elsif !values[:q].to_s.strip.length.between?(3, 120)
            key(:q).failure("must be between 3 and 120 characters")
          end
        end
      end
    end
  end
end
