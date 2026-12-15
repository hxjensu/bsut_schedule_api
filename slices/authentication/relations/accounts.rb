# frozen_string_literal: true

module Authentication
  module Relations
    class Accounts < Authentication::DB::Relation
      schema :accounts, infer: true do
        associations do
          has_many :account_scopes
          has_many :account_permission_grants
        end
      end

      use :pagination
      per_page 20
    end
  end
end
