# frozen_string_literal: true

ROM::SQL.migration do
  change do
    run "SET search_path TO public"

    # Subjects (disciplines) — name + short_name trigram search
    run %(CREATE INDEX IF NOT EXISTS idx_subjects_name_trgm
          ON subjects USING GIN (name gin_trgm_ops))
    run %(CREATE INDEX IF NOT EXISTS idx_subjects_short_name_trgm
          ON subjects USING GIN (short_name gin_trgm_ops))

    # Kafedras (departments) — name + short_name trigram search
    run %(CREATE INDEX IF NOT EXISTS idx_kafedras_name_trgm
          ON kafedras USING GIN (name gin_trgm_ops))
    run %(CREATE INDEX IF NOT EXISTS idx_kafedras_short_name_trgm
          ON kafedras USING GIN (short_name gin_trgm_ops))

    # Teachers — full FIO expression index
    run %(CREATE INDEX IF NOT EXISTS idx_teachers_fio_trgm
          ON teachers USING GIN (
            (last_name || ' ' || first_name || ' ' || middle_name) gin_trgm_ops
          ))
  end
end
