# frozen_string_literal: true

module Admin
  module Contracts
    module AuditLogs
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:entity_type).maybe(:string)
          optional(:entity_id).maybe(:integer)
          optional(:user_id).maybe(:string)
          optional(:date_from).maybe(:date)
          optional(:date_to).maybe(:date)
          optional(:page).maybe(:integer)
          optional(:per_page).maybe(:integer)
        end
      end
    end
  end
end
