# frozen_string_literal: true

module Admin
  module Relations
    class Specialities < Admin::DB::Relation
      schema :specialities, infer: true do 
        associations do 
          belongs_to :faculty
        end
      end
      use :pagination
      per_page 20
    end
  end
end
