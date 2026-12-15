# frozen_string_literal: true

module Admin
  module Structs
    class Room < Admin::DB::Struct
      # Whether the room can seat large groups without splitting.
      def large?(threshold: 50)
        capacity.to_i >= threshold
      end

      # Display label composed from building name when the association is combined.
      def display_label
        return name.to_s unless attributes.key?(:building)

        building_name = building.respond_to?(:name) ? building.name.to_s : ""
        building_name.empty? ? name.to_s : "#{building_name} / #{name}"
      end
    end
  end
end
