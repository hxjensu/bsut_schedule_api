# frozen_string_literal: true

module Admin
  module Authorization
    # Carries the stable subject-identity link for a teacher account.
    # All self-service reads derive their scope from `teacher_id` — never from
    # user-supplied params — eliminating the IDOR / id-tampering surface.
    class TeacherIdentity
      attr_reader :teacher_id

      def initialize(teacher_id)
        raise ArgumentError, "teacher_id is required for TeacherIdentity" if teacher_id.nil?

        @teacher_id = teacher_id.to_i
        freeze
      end

      # Reserved interface for parity with future StudentIdentity.
      def student_id = nil
    end
  end
end
