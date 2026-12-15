# frozen_string_literal: true

module Admin
  module Serializers
    class SubjectSerializer < Admin::Serializer
      set_type :subject
      
      attributes :name, :short_name
    end
  end
end