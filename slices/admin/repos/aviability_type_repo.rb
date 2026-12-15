# frozen_string_literal: true

module Admin
  module Repos
    class AviabilityTypeRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk
      def all_recent(page:, per_page:)
        aviability_types.page(page).per_page(per_page).select(:id, :name).to_a
      end

      def delete_with_dependency_check(id)
        type_id = Integer(id)

        transaction do
          aviability_type = aviability_types.dataset.where(id: type_id).for_update.first
          next({ status: :missing }) unless aviability_type

          availability_count = aviability_types.dataset.db[:room_avialabilities]
            .where(aviability_type_id: type_id).count
          next({ status: :blocked, aviability_type:, dependencies: { room_avialabilities: availability_count } }) if availability_count.positive?

          deleted = aviability_types.dataset.where(id: type_id).delete
          deleted.positive? ? { status: :deleted, aviability_type: } : { status: :missing }
        end
      rescue ArgumentError, TypeError
        { status: :missing }
      end
    end
  end
end
