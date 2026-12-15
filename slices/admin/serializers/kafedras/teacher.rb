# frozen_string_literal: true

module Admin
  module Serializers
    module Kafedras
      class Teacher
        def call(teachers)          
          Admin::Serializers::TeacherSerializer.new(teachers).serializable_hash.to_json
        end
      end
    end
  end
end