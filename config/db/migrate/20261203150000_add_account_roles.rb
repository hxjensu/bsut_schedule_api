# frozen_string_literal: true

ROM::SQL.migration do
  up do
    alter_table :accounts do
      add_column :roles, "text[]", null: false, default: Sequel.lit("ARRAY[]::text[]")
    end
    run "UPDATE accounts SET roles = ARRAY[role]"
    alter_table :accounts do
      add_constraint(:accounts_roles_check, Sequel.lit(
        "cardinality(roles) BETWEEN 1 AND 6 AND roles[1] = role AND roles <@ ARRAY['super_admin','faculty_admin','kafedra_admin','scheduler','teacher','student']::text[]"
      ))
    end
  end

  down do
    alter_table(:accounts) { drop_column :roles }
  end
end
