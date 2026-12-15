# frozen_string_literal: true

module Admin
  module Relations
    class ActivityTypes < Admin::DB::Relation
      schema :activity_types, infer: true do 
        associations do 
          has_many :room_types
        end
      end
    end
  end
end
