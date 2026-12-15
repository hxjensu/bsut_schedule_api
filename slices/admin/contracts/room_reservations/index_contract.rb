# frozen_string_literal: true

module Admin
  module Contracts
    module RoomReservations
      class IndexContract < Dry::Validation::Contract
        params do
          optional(:room_id).maybe(:integer)
          optional(:date_from).maybe(:date)
          optional(:date_to).maybe(:date)
          optional(:page).maybe(:integer)
          optional(:per_page).maybe(:integer)
        end
      end
    end
  end
end
