# frozen_string_literal: true

require "json"

module APIGeteway
  module Queries
    class DatedAssignments
      def initialize(relation)
        @db = relation.dataset.naked.db
      end

      def teachers(ids:)
        selected = ids.map(&:to_i)
        return [] if selected.empty?

        rows = teacher_scope.where(Sequel[:teacher_on_kafedras][:id] => selected).all
          .to_h { |row| [row[:membership_id], teacher_hash(row)] }
        selected.filter_map { |id| rows[id] }
      end

      def rooms(ids:)
        selected = ids.map(&:to_i)
        return [] if selected.empty?

        rows = room_scope.where(Sequel[:rooms][:id] => selected).all
          .to_h { |row| [row[:id], row.transform_keys(&:to_s)] }
        selected.filter_map { |id| rows[id] }
      end

      def choices(kind:, ids:)
        if kind == "teachers"
          teachers(ids: ids).map do |row|
            { id: row["teacher_on_kafedra_id"], label: %w[last_name first_name middle_name].map { |key| row[key] }.compact.join(" "), detail: row["kafedra_name"] }
          end
        else
          rooms(ids: ids).map { |row| room_choice(row) }
        end
      end

      def search(kind:, query:)
        pattern = "%#{query.gsub(/[\\%_]/) { |character| "\\#{character}" }}%"
        if kind == "teachers"
          teacher_scope.where(Sequel.ilike(Sequel.join([Sequel[:teachers][:last_name], Sequel[:teachers][:first_name], Sequel[:teachers][:middle_name]], " "), pattern))
            .order(Sequel[:teachers][:last_name], Sequel[:teachers][:first_name], Sequel[:teacher_on_kafedras][:id])
            .limit(40).all.map do |row|
              { id: row[:membership_id], label: [row[:last_name], row[:first_name], row[:middle_name]].compact.join(" "), detail: row[:kafedra_name] }
            end
        else
          room_scope.where(Sequel.|(Sequel.ilike(Sequel[:rooms][:number], pattern), Sequel.ilike(Sequel[:rooms][:name], pattern),
                                   Sequel.ilike(Sequel.cast(Sequel[:buildings][:number], String), pattern)))
            .order(Sequel[:rooms][:number], Sequel[:rooms][:id]).limit(40).all.map { |row| room_choice(row.transform_keys(&:to_s)) }
        end
      end

      def self.array(value)
        value = JSON.parse(value) if value.is_a?(String)
        value = value.to_a if value.respond_to?(:to_a) && !value.respond_to?(:keys)
        value.is_a?(Array) ? value : []
      end

      private

      def room_scope
        @db[:rooms].left_join(:buildings, id: :building_id)
          .select(Sequel[:rooms][:id], Sequel[:rooms][:name], Sequel[:rooms][:number], Sequel[:buildings][:number].as(:building_number))
      end

      def room_choice(row)
        { id: row["id"], label: [row["number"], row["name"]].compact.map(&:to_s).reject(&:empty?).join(" · "),
          detail: row["building_number"] ? "Корпус #{row['building_number']}" : nil }
      end

      def teacher_scope
        @db[:teacher_on_kafedras]
          .join(:teachers, id: :teacher_id)
          .join(:kafedras, id: Sequel[:teacher_on_kafedras][:kafedra_id])
          .select(Sequel[:teacher_on_kafedras][:id].as(:membership_id), Sequel[:teachers][:id],
                  Sequel[:teachers][:first_name], Sequel[:teachers][:last_name], Sequel[:teachers][:middle_name],
                  Sequel[:kafedras][:name].as(:kafedra_name))
      end

      def teacher_hash(row)
        { "id" => row[:id], "teacher_on_kafedra_id" => row[:membership_id],
          "first_name" => row[:first_name], "last_name" => row[:last_name], "middle_name" => row[:middle_name],
          "kafedra_name" => row[:kafedra_name] }
      end
    end
  end
end
