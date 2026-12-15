# frozen_string_literal: true

module Admin
  module Serializers
    class PostSerializer < Admin::Serializer
      set_type :post
      
      attributes :name, :short_name
    end
  end
end