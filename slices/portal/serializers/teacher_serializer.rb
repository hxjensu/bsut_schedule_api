# frozen_string_literal: true

# Security: `sovmestitel` is intentionally excluded — portal clients must not
# know whether a teacher holds a concurrent appointment.
class Portal::Serializers::TeacherSerializer < Portal::Serializer
  set_type :teacher
  attributes :first_name, :middle_name, :last_name

  belongs_to :post,            serializer: Portal::Serializers::PostSerializer
  belongs_to :academic_degree, serializer: Portal::Serializers::AcademicDegreeSerializer
  belongs_to :academic_title,  serializer: Portal::Serializers::AcademicTitleSerializer
end
