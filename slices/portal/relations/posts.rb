# frozen_string_literal: true

module Portal
  module Relations
    class Posts < Portal::DB::Relation
      schema :posts, infer: true
      auto_struct true
    end
  end
end
