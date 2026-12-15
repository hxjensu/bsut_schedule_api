# frozen_string_literal: true

module Admin
  module Authorization
    # Minimal subject-identity interface.
    #
    # A SubjectIdentity encapsulates the self-service read queries for a given
    # account type (teacher, or in the future student). Concrete implementations:
    #
    #   TeacherIdentity  — resolves /me/* queries from current_account.teacher_id
    #
    # Student support is intentionally deferred (YAGNI): add a StudentIdentity class
    # here when student accounts are introduced.
    #
    # Interface (all implementations must respond to):
    #   #teacher_id → Integer | nil    (nil for non-teacher identities)
    #   #student_id → Integer | nil    (nil for non-student identities, reserved)
    module SubjectIdentity
      # Factory: given a CurrentAccount, return the appropriate identity object.
      # Returns nil for admin accounts that have no self-service identity.
      def self.for_account(account)
        return TeacherIdentity.new(account.teacher_id) if account.teacher?

        # student slot — reserved for future StudentIdentity
        nil
      end
    end
  end
end
