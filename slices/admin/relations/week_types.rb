# frozen_string_literal: true

require "api_geteway/week_parity"

module Admin
  module Relations
    class WeekTypes < Admin::DB::Relation
      schema :week_types, infer: true

      # Parity rule lives in APIGeteway::WeekParity — this delegates, it doesn't decide.
      def id_by_time(time)
        type = APIGeteway::WeekParity.code_for(time)
        select(:id).where(code: type).limit(1).one
      end
    end
  end
end
