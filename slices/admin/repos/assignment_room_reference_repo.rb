# frozen_string_literal: true

module Admin
  module Repos
    class AssignmentRoomReferenceRepo < Admin::DB::Repo
      commands :create, update: :by_pk, delete: :by_pk

      def all_recent(page:, per_page:)
        aggregate.page(page).per_page(per_page).to_a
      end

      # Batch fetch reservations for a set of load requirement ids.
      # Returns { load_requirement_id => [AssignmentRoomReference, ...] }
      # Used by the load composition service to avoid N+1 queries.
      def for_requirements(requirement_ids:)
        return {} if requirement_ids.empty?

        ids_i = requirement_ids.map(&:to_i)

        # Step 1: map assignment_id → load_requirement_id (one query)
        assignment_map = teaching_assignments.dataset.naked
          .where(load_requirement_id: ids_i)
          .select(:id, :load_requirement_id)
          .all
          .each_with_object({}) { |row, h| h[row[:id]] = row[:load_requirement_id] }

        return ids_i.each_with_object({}) { |id, h| h[id] = [] } if assignment_map.empty?

        # Step 2: fetch references with room (one query)
        refs = assignment_room_references
          .combine(:room)
          .where(teaching_assignment_id: assignment_map.keys)
          .to_a

        # Step 3: group by load_requirement_id in Ruby
        result = ids_i.each_with_object({}) { |id, h| h[id] = [] }
        refs.each do |ref|
          req_id = assignment_map[ref.teaching_assignment_id]
          result[req_id] << ref if req_id
        end
        result
      end

      private

      # Driven by the presenter so CRUD responses match its combine_graph depth.
      def aggregate
        assignment_room_references.combine(
          *paths_to_combine(Admin::Presenters::AssignmentRoomReferencePresenter.combine_graph)
        )
      end
    end
  end
end
