# frozen_string_literal: true

module Admin
  module Serializers
    module Faculties
      class Index
        def call(faculties)          
          Admin::Serializers::FacultySerializer.new(faculties).serializable_hash.to_json
        end
      end
    end
  end
end