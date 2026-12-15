# frozen_string_literal: true

module Admin
  module Mv
    class Refresher < Admin::Operation
      include Dry::Monads[:result]

      MV_NAMES = %w[mv_teaching_load mv_teacher_time_constraints mv_room_reservations].freeze

      include Deps[rom: "db.rom"]

      def call
        conn = rom.gateways[:default].connection
        MV_NAMES.each do |mv|
          conn.run("REFRESH MATERIALIZED VIEW CONCURRENTLY #{mv}")
        end
        :refreshed
      rescue StandardError => e
        Hanami.app["logger"].error("Mv::Refresher failed",
                                    exception_class: e.class.name)
        throw_failure(Failure([:refresh_error, "request could not be processed"]))
      end
    end
  end
end
