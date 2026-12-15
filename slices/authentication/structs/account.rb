# frozen_string_literal: true

require "bcrypt"

module Authentication
  module Structs
    class Account < Authentication::DB::Struct
      def password_matches?(password)
        BCrypt::Password.new(password_digest) == password.to_s
      rescue BCrypt::Errors::InvalidHash
        false
      end

      def active? = status == "active"

      # account_scopes is only present when the relation was combined; guard so the struct
      # is still usable in bare reads.
      def scopes
        respond_to?(:account_scopes) ? Array(account_scopes) : []
      end

      def permission_grants
        rows = respond_to?(:account_permission_grants) ? Array(account_permission_grants) : []
        rows.map do |grant|
          { permission: grant.permission, scope_type: grant.scope_type, scope_id: grant.scope_id.to_i }
        end
      end

      def faculty_ids = scopes.map(&:faculty_id).compact
      def kafedra_ids = scopes.map(&:kafedra_id).compact

      # Claims embedded into the access token so authorization needs no DB lookup.
      # `teacher_id` carries the stable subject-identity link (nil for non-teacher accounts).
      # `must_change_password` is baked in so the gate needs no DB hit; the password-change
      # operation rotates tokens immediately, making the old (stale) claim unreplayable.
      def token_claims
        {
          sub: id,
          session_version: session_version,
          role: role,
          roles: roles,
          teacher_id: respond_to?(:teacher_id) ? teacher_id : nil,
          must_change_password: respond_to?(:must_change_password) ? must_change_password : false,
          scopes: { faculty_ids: faculty_ids, kafedra_ids: kafedra_ids },
          permission_grants: permission_grants
        }
      end

      # Safe projection for API responses — never exposes password_digest.
      def public_attributes
        {
          id: id,
          email: email,
          role: role,
          roles: roles,
          status: status,
          teacher_id: respond_to?(:teacher_id) ? teacher_id : nil,
          scopes: scopes.map { |s| { faculty_id: s.faculty_id, kafedra_id: s.kafedra_id } },
          permission_grants: permission_grants
        }
      end
    end
  end
end
