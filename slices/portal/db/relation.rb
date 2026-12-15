# frozen_string_literal: true

class Portal::DB::Relation < APIGeteway::DB::Relation
  use :pagination
  per_page 20
end
