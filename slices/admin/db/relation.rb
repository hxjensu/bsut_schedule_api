# frozen_string_literal: true

module Admin
  module DB
    class Relation < APIGeteway::DB::Relation
      use :pagination
      per_page 20
    end
  end
end
