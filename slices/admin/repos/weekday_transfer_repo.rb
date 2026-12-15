# frozen_string_literal: true

module Admin
  module Repos
    class WeekdayTransferRepo < Admin::DB::Repo
      commands :create, delete: :by_pk

      def all_recent(page:, per_page:)
        weekday_transfers.order(Sequel.desc(:transfer_date)).page(page).per_page(per_page).to_a
      end
    end
  end
end
