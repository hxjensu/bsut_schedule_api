# frozen_string_literal: true

module Admin
  module Serializers
    module Semesters
      class Index
        def call(semesters)
          Admin::Serializers::SemesterSerializer.new(semesters).serializable_hash.to_json
        end
      end
    end
  end
end