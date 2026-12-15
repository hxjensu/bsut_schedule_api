# frozen_string_literal: true

module Admin
  module Contracts
    module Me
      class RoomReservationsIndexContract < Dry::Validation::Contract
        params do
          optional(:date_from).maybe(:date)
          optional(:date_to).maybe(:date)
          optional(:page).maybe(:integer)
          optional(:per_page).maybe(:integer)
        end
      end
    end
  end
end
