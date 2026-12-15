# frozen_string_literal: true

module Admin
  module Structs
    class Teacher < Admin::DB::Struct
      # Full formatted name in the Russian FIO order.
      def full_name
        [last_name, first_name, middle_name].compact.reject(&:empty?).join(" ")
      end

      # True when the teacher is a part-time (совместитель) appointment.
      def combined? = !!sovmestitel

      # Short display label used in dropdowns and schedule grids.
      def short_name
        return full_name if first_name.nil? && middle_name.nil?

        parts = [last_name]
        parts << "#{first_name[0]}." if first_name.to_s.length.positive?
        parts << "#{middle_name[0]}." if middle_name.to_s.length.positive?
        parts.join(" ")
      end
    end
  end
end
