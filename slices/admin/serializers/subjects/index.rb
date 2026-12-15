# frozen_string_literal: true

module Admin
  module Serializers
    module Subjects
      class Index
        def call(subjects)          
          Admin::Serializers::SubjectSerializer.new(subjects).serializable_hash.to_json
        end
      end
    end
  end
end