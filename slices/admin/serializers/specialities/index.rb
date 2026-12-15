# frozen_string_literal: true

module Admin
  module Serializers
    module Specialities
      class Index
        def call(resource)
          options = { include: [:faculty] }
          Admin::Serializers::SpecialitySerializer.new(resource, options).serializable_hash.to_json
        end
      end
    end
  end
end
