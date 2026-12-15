# frozen_string_literal: true

module Admin
  module Relations
    class Faculties < Admin::DB::Relation
      schema :faculties, infer: true do 
        associations do 
          has_many :kafedras
          has_many :specialities
        end
      end
    end
  end
end
