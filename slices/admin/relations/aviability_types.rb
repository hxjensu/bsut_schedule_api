# frozen_string_literal: true

module Admin
  module Relations
    class AviabilityTypes < Admin::DB::Relation
      schema :aviability_types, infer: true do 
        associations do 
          has_many :room_avialabilities
        end
      end
    end
  end
end
