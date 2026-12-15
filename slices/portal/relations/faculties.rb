# frozen_string_literal: true

module Portal
  module Relations
    class Faculties < Portal::DB::Relation
      schema :faculties, infer: true do
        associations do
          has_many :kafedras
          has_many :specialities
        end
      end

      auto_struct true
    end
  end
end
