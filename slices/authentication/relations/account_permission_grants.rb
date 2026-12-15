# frozen_string_literal: true

module Authentication
  module Relations
    class AccountPermissionGrants < Authentication::DB::Relation
      schema :account_permission_grants, infer: true do
        associations do
          belongs_to :account
        end
      end
    end
  end
end
