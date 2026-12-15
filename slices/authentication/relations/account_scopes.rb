# frozen_string_literal: true

module Authentication
  module Relations
    class AccountScopes < Authentication::DB::Relation
      schema :account_scopes, infer: true do
        associations do
          belongs_to :account
        end
      end
    end
  end
end
