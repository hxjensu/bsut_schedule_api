# frozen_string_literal: true

module Admin
  module Serializers
    module Specialities
      class Default
        def call(specialities)
          options = { include: [:faculty] }
          Admin::Serializers::SpecialitySerializer.new(specialities, options).serializable_hash.to_json
        end
      end
    end
  end
end