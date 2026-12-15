# frozen_string_literal: true

# Extends the `accounts` table to support teacher-identity accounts and the
# must_change_password security gate.
#
# Changes:
#   + accounts.teacher_id  — integer FK → teachers, nullable, partial-unique (non-NULL only).
#                            Carries the subject-identity link for self-service teacher accounts.
#                            Admin accounts that happen to be teachers also set this; accounts
#                            with no teacher counterpart leave it NULL.
#   + accounts.must_change_password — boolean, NOT NULL, default false.
#                            When true, every endpoint except POST /auth/password and
#                            DELETE /auth/sessions returns 403 until the password is changed.
#                            Cleared atomically when the password-change operation rotates tokens.
#   ~ accounts_role_check  — constraint extended to allow 'teacher' and 'student' roles.
#
# Reversible: down restores the original constraint and drops the columns + index.
ROM::SQL.migration do
  up do
    alter_table :accounts do
      add_foreign_key :teacher_id, :teachers, null: true, on_delete: :set_null
      add_column :must_change_password, TrueClass, null: false, default: false
    end

    # Partial unique index — prevents two accounts from owning the same teacher identity,
    # while still allowing many NULL teacher_id rows (one per admin account that has no link).
    run <<~SQL
      CREATE UNIQUE INDEX accounts_teacher_id_unique_idx
        ON accounts (teacher_id)
        WHERE teacher_id IS NOT NULL;
    SQL

    # Update the role CHECK constraint to include teacher and student.
    run "ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_role_check;"
    run <<~SQL
      ALTER TABLE accounts
        ADD CONSTRAINT accounts_role_check
        CHECK (role = ANY (ARRAY[
          'super_admin', 'faculty_admin', 'kafedra_admin',
          'scheduler', 'teacher', 'student'
        ]));
    SQL
  end

  down do
    run "ALTER TABLE accounts DROP CONSTRAINT IF EXISTS accounts_role_check;"
    run <<~SQL
      ALTER TABLE accounts
        ADD CONSTRAINT accounts_role_check
        CHECK (role = ANY (ARRAY[
          'super_admin', 'faculty_admin', 'kafedra_admin', 'scheduler'
        ]));
    SQL

    run "DROP INDEX IF EXISTS accounts_teacher_id_unique_idx;"

    alter_table :accounts do
      drop_column :must_change_password
      drop_column :teacher_id
    end
  end
end
