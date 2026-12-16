-- Migration 0001: replace random owner IDs with sequential user codes (UA 0001, UA 0002, ...).
-- NOT YET APPLIED. Review, take a backup, then run once against the Neon database.
-- Table list is taken from worker/index.js; confirm it against the live schema first.

BEGIN;

-- 1. Mapping table: one row per existing owner ID, numbered in a stable order.
CREATE TABLE IF NOT EXISTS aac_user_codes (
  owner_id   TEXT PRIMARY KEY,
  code_seq   INTEGER UNIQUE NOT NULL,
  code       TEXT UNIQUE NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO aac_user_codes (owner_id, code_seq, code)
SELECT owner_id,
       row_number() OVER (ORDER BY owner_id) AS code_seq,
       'UA ' || lpad(row_number() OVER (ORDER BY owner_id)::text, 4, '0') AS code
FROM (
  SELECT owner_id FROM aac_shared_library
  UNION SELECT owner_id FROM aac_categories
  UNION SELECT owner_id FROM aac_custom_items
  UNION SELECT owner_id FROM aac_intention_categories
  UNION SELECT owner_id FROM aac_item_categories
  UNION SELECT owner_id FROM aac_context_expressions
  UNION SELECT owner_id FROM aac_favorites
  UNION SELECT owner_id FROM aac_folders
  UNION SELECT owner_id FROM aac_folder_items
  UNION SELECT owner_id FROM aac_tile_prefs
  UNION SELECT owner_id FROM aac_settings
  UNION SELECT owner_id FROM aac_tile_overrides
) AS owners
WHERE owner_id IS NOT NULL
ON CONFLICT (owner_id) DO NOTHING;

-- 2. Rewrite owner_id in every table that stores it.
UPDATE aac_shared_library      t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_categories          t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_custom_items        t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_intention_categories t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_item_categories     t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_context_expressions t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_favorites           t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_folders             t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_folder_items        t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_tile_prefs          t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_settings            t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;
UPDATE aac_tile_overrides      t SET owner_id = m.code FROM aac_user_codes m WHERE t.owner_id = m.owner_id;

COMMIT;
