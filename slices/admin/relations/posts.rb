# frozen_string_literal: true

module Admin
  module Relations
    class Posts < Admin::DB::Relation
      schema :posts, infer: true do 
         associations do 
          has_many :teachers
         end
      end
    end
  end
end
