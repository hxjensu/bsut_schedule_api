# frozen_string_literal: true

module Portal
  module Relations
    class RoomTypes < Portal::DB::Relation
      schema :room_types, infer: true
      auto_struct true
    end
  end
end
