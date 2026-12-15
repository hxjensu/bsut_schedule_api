# frozen_string_literal: true

# Serializes APIGeteway::Queries::StudyingGroupResult Struct instances.
class Portal::Serializers::StudyingGroupSerializer < Portal::Serializer
  set_type :studying_group

  attribute(:speciality_name)   { |r| r.speciality_name }
  attribute(:course)            { |r| r.course }
  attribute(:students_now)      { |r| r.students_now }
  attribute(:group_semester_id) { |r| r.group_semester_id }
  attribute(:funding_basis) { |r| r.funding_basis }
  attribute(:year_of_admission) { |r| r.year_of_admission }
  attribute(:duration_of_study) { |r| r.duration_of_study }
end
