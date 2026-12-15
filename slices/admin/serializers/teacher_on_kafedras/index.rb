# frozen_string_literal: true

module Admin
  module Serializers
    module TeacherOnKafedras
      class Index
        def call(teachers)  
          options = { include: [:kafedra, :teacher] }      
          Admin::Serializers::TeacherOnKafedraSerializer.new(teachers, options).serializable_hash.to_json
        end
      end
    end
  end
end