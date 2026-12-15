# frozen_string_literal: true

ROM::SQL.migration do
  up do
    create_table :account_permission_grants do
      primary_key :id
      foreign_key :account_id, :accounts, type: :uuid, null: false, on_delete: :cascade
      column :permission, String, null: false
      column :scope_type, String, null: false
      column :scope_id, Integer, null: false, default: 0
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP

      constraint :account_permission_grants_scope_check, Sequel.lit(
        "(permission = 'references.manage' AND scope_type = 'university' AND scope_id = 0) OR " \
        "(permission = 'schedule.publish' AND ((scope_type = 'university' AND scope_id = 0) OR " \
        "(scope_type IN ('faculty', 'kafedra') AND scope_id > 0)))"
      )
      index %i[account_id permission scope_type scope_id], unique: true,
        name: :account_permission_grants_unique_idx
      index %i[permission scope_type scope_id], name: :account_permission_grants_scope_idx
    end

    create_table :security_audit_events do
      primary_key :id
      # Keep the actor's UUID as immutable historical identity without a cascading FK.
      column :actor_account_id, :uuid
      column :action, String, null: false
      column :entity_type, String, null: false
      column :entity_id, String, null: true
      column :before_data, :jsonb
      column :after_data, :jsonb
      column :created_at, DateTime, null: false, default: Sequel::CURRENT_TIMESTAMP
      index %i[entity_type entity_id]
      index :created_at
      index :actor_account_id
    end

    run <<~SQL
      ALTER TABLE audit_logs DROP CONSTRAINT IF EXISTS audit_logs_user_id_fkey;

      CREATE OR REPLACE FUNCTION validate_account_permission_grant_scope() RETURNS trigger AS $$
      BEGIN
        IF NEW.scope_type = 'faculty' AND NOT EXISTS (SELECT 1 FROM faculties WHERE id = NEW.scope_id) THEN
          RAISE EXCEPTION 'permission grant references missing faculty %', NEW.scope_id;
        END IF;
        IF NEW.scope_type = 'kafedra' AND NOT EXISTS (SELECT 1 FROM kafedras WHERE id = NEW.scope_id) THEN
          RAISE EXCEPTION 'permission grant references missing kafedra %', NEW.scope_id;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER account_permission_grants_scope_exists
        BEFORE INSERT OR UPDATE ON account_permission_grants
        FOR EACH ROW EXECUTE FUNCTION validate_account_permission_grant_scope();

      CREATE OR REPLACE FUNCTION reject_audit_log_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'audit_logs are append-only';
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER audit_logs_no_update
        BEFORE UPDATE OR DELETE ON audit_logs
        FOR EACH ROW EXECUTE FUNCTION reject_audit_log_mutation();

      CREATE TRIGGER security_audit_events_no_update
        BEFORE UPDATE OR DELETE ON security_audit_events
        FOR EACH ROW EXECUTE FUNCTION reject_audit_log_mutation();
    SQL
  end

  down do
    run "DROP TRIGGER IF EXISTS audit_logs_no_update ON audit_logs"
    run "DROP TRIGGER IF EXISTS security_audit_events_no_update ON security_audit_events"
    run "DROP TRIGGER IF EXISTS account_permission_grants_scope_exists ON account_permission_grants"
    run "DROP FUNCTION IF EXISTS reject_audit_log_mutation()"
    run "DROP FUNCTION IF EXISTS validate_account_permission_grant_scope()"
    run <<~SQL
      ALTER TABLE audit_logs DROP CONSTRAINT IF EXISTS audit_logs_user_id_fkey;
      ALTER TABLE audit_logs
        ADD CONSTRAINT audit_logs_user_id_fkey FOREIGN KEY (user_id)
        REFERENCES accounts(id) ON DELETE SET NULL;
    SQL
    drop_table :security_audit_events
    drop_table :account_permission_grants
  end
end
