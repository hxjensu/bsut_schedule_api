# frozen_string_literal: true

module Admin
  module Serializers
    class TeacherSerializer < Admin::Serializer
      set_type :teacher
      
      attributes :first_name, :middle_name, :last_name, :sovmestitel

      belongs_to :post, serializer: Admin::Serializers::PostSerializer
      belongs_to :academic_degree, serializer: Admin::Serializers::AcademicDegreeSerializer
      belongs_to :academic_title, serializer: Admin::Serializers::AcademicTitleSerializer

      # Proc serializer + lazy_load_data: jsonapi-serializer's default relationship-
      # linkage path calls a "teacher_on_kafedra_ids" method this ROM struct never
      # defines; lazy_load_data skips that computation entirely unless this path is
      # explicitly requested via `include:` (see TeacherPresenter#includes).
      has_many :teacher_on_kafedras, serializer: ->(*) { Admin::Serializers::TeacherOnKafedraSerializer },
                                     lazy_load_data: true
    end
  end
end