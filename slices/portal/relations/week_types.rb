# frozen_string_literal: true

require "api_geteway/week_parity"

module Portal
  module Relations
    class WeekTypes < Portal::DB::Relation
      schema :week_types, infer: true
      auto_struct true

      # Returns {id:, name:, code:} for the week_type at 'at'.
      # Parity rule lives in APIGeteway::WeekParity — this delegates, it doesn't decide.
      def id_by_time(time)
        type = APIGeteway::WeekParity.code_for(time)
        select(:id, :name, :code).where(code: type).limit(1).one
      end
    end
  end
end
