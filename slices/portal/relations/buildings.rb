# frozen_string_literal: true

module Portal
  module Relations
    class Buildings < Portal::DB::Relation
      schema :buildings, infer: true do
        associations do
          has_many :rooms
        end
      end

      auto_struct true
    end
  end
end
