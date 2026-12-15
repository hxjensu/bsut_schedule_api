# frozen_string_literal: true

ROM::SQL.migration do
  # Add your migration here.
  #
  # See https://guides.hanamirb.org/v2.3/database/migrations/ for details.
  up do
    run <<~SQL
      CREATE EXTENSION IF NOT EXISTS postgis;
      CREATE EXTENSION IF NOT EXISTS pgrouting;
      CREATE EXTENSION IF NOT EXISTS pgcrypto;
      CREATE EXTENSION IF NOT EXISTS btree_gist;
      CREATE EXTENSION IF NOT EXISTS pg_trgm;
    SQL
  end

  down do
    run <<~SQL
      DROP EXTENSION IF EXISTS pg_trgm;
      DROP EXTENSION IF EXISTS btree_gist;
      DROP EXTENSION IF EXISTS pgcrypto;
      DROP EXTENSION IF EXISTS pgrouting;
      DROP EXTENSION IF EXISTS postgis;
    SQL
  end
end
