# Phase 4 — SQLite Database and Data-Model Design

**Sources of Truth:** `docs/aac-upgrade/phase-1-audit.md`, `docs/aac-upgrade/phase-2-architecture.md`, `docs/aac-upgrade/phase-3-asset-map.md`, `lib/data/database.dart`, `lib/data/models.dart`, `lib/data/repository.dart`, `lib/data/tile_repository.dart`.  
**Scope:** Backward-compatible SQLite v10 → v11 schema design, data-integrity rules, migration safety, and repository method mapping. No database or code changes are applied in this phase.

---

## 1. Existing Database Summary (Version 10)

- **Location:** `<getDatabasesPath()>/aac.db` on Android/iOS; Web/Desktop use `InMemoryRepository.loadFromSeed()`.
- **Version & Foreign Keys:** `kCurrentDatabaseVersion = 10` with `PRAGMA foreign_keys = ON` in `onConfigure`.
- **Backup & Migration Mechanism:** Before `openDatabase()`, `backupDatabaseBeforeMigration()` reads SQLite header bytes `60..63` (`user_version`) and copies `aac.db` (plus `-wal`/`-shm`) to `aac.db.v<version>.bak` when `user_version < targetVersion`. `onUpgrade` runs incremental `if (oldVersion < N)` blocks (`v1` → `v10`), followed by `_seedIfNeeded()` gated by `settings['seed_version']` (`22`).
- **Existing 10 Tables:**
  - `categories` (`id` PK, `slug` UNIQUE, `name_am/en/om/ti`, `color`, `icon`, `sort_order`).
  - `subcategories` (`id` PK, `category_id` FK→`categories(id) ON DELETE CASCADE`, `slug`, `name_*`, `icon`, `sort_order`).
  - `items` (`id` PK, `slug` UNIQUE, `category_id` FK→`categories(id) ON DELETE CASCADE`, `subcategory_id` FK→`subcategories(id) ON DELETE SET NULL`, 4-lang labels, `symbol_path`/`image_path`, `audio_path` + `audio_en/am/om/ti`, `word_type`, `grammar_role`, `semantic_tags`, `accepts_tags`, `related_json`, `is_custom`, `is_quick_access`, `article_*`, `is_plural_*`, `sentence_override_*`, `communicator_category`, `also_in_categories`, `template_type`, `is_hidden`, `position`, `sort_order`). Index: `idx_items_category(category_id, sort_order)`.
  - `user_layouts` (`tile_id` PK, `position`), `saved_sentences` (`id` PK, `tile_ids`, `sentence_text`, `created_at`), `settings` (`name` PK, `value`), `word_transitions` (`(prev2, prev1, next_label)` PK, `count`).
  - `favorites` (`tile_key` PK, `sort_order`, `created_at`), `recent_tiles` (`tile_key` PK, `spoken_text`, `use_count`, `used_at`), `communicator_tile_prefs` (`tile_key` PK, `communicator_category`, `custom_position`, `is_hidden`).
- **Canonical Tile Keys:** Seeded items use `<cat>.<slug>` (e.g., `objects.phone`), standalone seed tiles use `extra:<slug>`, and caregiver items use `custom:<id>`.

---

## 2. Recommended Schema Changes (v10 → v11 — Additive Only)

To minimize risk and avoid duplicating existing tables, v11 keeps all 10 v10 tables intact, reuses `categories`, `items`, `favorites`, `recent_tiles`, `communicator_tile_prefs`, and `settings`, and adds **only 5 lightweight tables** plus **1 nullable column** on `favorites`.

*Design choice:* The 5 communication intentions (`greeting`, `response`, `request`, `question`, `preference`) are fixed domain constants enforced via SQLite `CHECK` constraints rather than a static lookup table.

### New Tables & Columns

1. **`intention_categories`** — Maps the 5 intentions to existing `categories` with per-intention order and visibility:
   ```sql
   CREATE TABLE IF NOT EXISTS intention_categories (
     intention TEXT NOT NULL CHECK (intention IN ('greeting','response','request','question','preference')),
     category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
     sort_order INTEGER NOT NULL DEFAULT 0,
     is_visible INTEGER NOT NULL DEFAULT 1,
     PRIMARY KEY (intention, category_id)
   );
   CREATE INDEX IF NOT EXISTS idx_intention_categories_order
     ON intention_categories(intention, is_visible, sort_order);
   ```

2. **`item_categories`** — Many-to-many link allowing any reusable item (`tile_key`) to belong to multiple categories without duplicating `items` rows:
   ```sql
   CREATE TABLE IF NOT EXISTS item_categories (
     tile_key TEXT NOT NULL,
     category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
     sort_order INTEGER NOT NULL DEFAULT 0,
     PRIMARY KEY (tile_key, category_id)
   );
   CREATE INDEX IF NOT EXISTS idx_item_categories_cat
     ON item_categories(category_id, sort_order);
   ```

3. **`item_context_expressions`** — Optional per-intention Amharic/multilingual expression & audio overrides for any reusable item:
   ```sql
   CREATE TABLE IF NOT EXISTS item_context_expressions (
     tile_key TEXT NOT NULL,
     intention TEXT NOT NULL CHECK (intention IN ('greeting','response','request','question','preference')),
     text_am TEXT,
     text_en TEXT,
     text_om TEXT,
     text_ti TEXT,
     audio_am TEXT,
     audio_en TEXT,
     audio_om TEXT,
     audio_ti TEXT,
     is_custom_override INTEGER NOT NULL DEFAULT 0,
     PRIMARY KEY (tile_key, intention)
   );
   ```

4. **`folders`** — Caregiver-created flat folders (1-level for AAC motor/cognitive simplicity; no nesting required):
   ```sql
   CREATE TABLE IF NOT EXISTS folders (
     id INTEGER PRIMARY KEY AUTOINCREMENT,
     name_am TEXT NOT NULL,
     name_en TEXT,
     name_om TEXT,
     name_ti TEXT,
     icon_path TEXT,
     color INTEGER NOT NULL DEFAULT 4282735204,
     intention TEXT CHECK (intention IS NULL OR intention IN ('greeting','response','request','question','preference')),
     sort_order INTEGER NOT NULL DEFAULT 0,
     is_visible INTEGER NOT NULL DEFAULT 1,
     created_at INTEGER NOT NULL
   );
   ```

5. **`folder_items`** — Many-to-many association reusing canonical `tile_key`s inside folders:
   ```sql
   CREATE TABLE IF NOT EXISTS folder_items (
     folder_id INTEGER NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
     tile_key TEXT NOT NULL,
     sort_order INTEGER NOT NULL DEFAULT 0,
     added_at INTEGER NOT NULL,
     PRIMARY KEY (folder_id, tile_key)
   );
   CREATE INDEX IF NOT EXISTS idx_folder_items_folder
     ON folder_items(folder_id, sort_order);
   ```

6. **Additive Column on `favorites`:**
   ```sql
   ALTER TABLE favorites ADD COLUMN default_intention TEXT
     CHECK (default_intention IS NULL OR default_intention IN ('greeting','response','request','question','preference'));
   ```

---

## 3. Updated Editable Mermaid ER Diagram

```mermaid
erDiagram
    CATEGORIES ||--o{ INTENTION_CATEGORIES : "mapped_by_intention"
    CATEGORIES ||--o{ ITEMS : "primary_category"
    CATEGORIES ||--o{ ITEM_CATEGORIES : "organizes"
    ITEMS ||--o{ ITEM_CATEGORIES : "reused_via_tile_key"

    ITEMS ||--o{ ITEM_CONTEXT_EXPRESSIONS : "has_context_expression"
    ITEMS ||--o| FAVORITES : "favorited_by_tile_key"
    ITEMS ||--o| RECENT_TILES : "tracked_by_tile_key"
    ITEMS ||--o| COMMUNICATOR_TILE_PREFS : "visibility_and_order"

    FOLDERS ||--o{ FOLDER_ITEMS : "contains"
    ITEMS ||--o{ FOLDER_ITEMS : "organized_via_tile_key"

    CATEGORIES {
        int id PK
        string slug UK
        string name_am
        string name_en
        int color
        int sort_order
    }
    INTENTION_CATEGORIES {
        string intention PK
        int category_id PK, FK
        int sort_order
        int is_visible
    }
    ITEMS {
        int id PK
        string slug UK
        int category_id FK
        string label_am
        string image_path
        string audio_am
        int is_custom
        int is_hidden
    }
    ITEM_CATEGORIES {
        string tile_key PK
        int category_id PK, FK
        int sort_order
    }
    ITEM_CONTEXT_EXPRESSIONS {
        string tile_key PK
        string intention PK
        string text_am
        string audio_am
        int is_custom_override
    }
    FAVORITES {
        string tile_key PK
        int sort_order
        int created_at
        string default_intention
    }
    FOLDERS {
        int id PK
        string name_am
        string icon_path
        int color
        string intention
        int sort_order
        int is_visible
    }
    FOLDER_ITEMS {
        int folder_id PK, FK
        string tile_key PK
        int sort_order
        int added_at
    }
```

---

## 4. Reusable Content Relationships

**Relationship chain:** `items (tile_key)` → `item_categories` → `categories` → `intention_categories` → `item_context_expressions`.

### Concrete Example: Phone (`objects.phone`)
- **Single Canonical Record (`items`):** `slug = 'objects.phone'` (`tile_key = 'objects.phone'`), `label_am = 'ስልክ'`, `image_path = 'symbols/phone.png'`, `audio_am = 'audio/am/phone.mp3'`.
- **Category Link (`item_categories`):** `('objects.phone', category_id_of('objects'))` (plus any extra categories a caregiver assigns).
- **Intention Reach (`intention_categories`):** Because `objects` is mapped to `request`, `question`, and `preference`, `objects.phone` appears automatically in all three intentions without duplicating the row, image, or audio file.
- **Folder Reuse (`folder_items`):** A caregiver can also add `('my_folder_id', 'objects.phone')` to a custom folder; removing it from the folder only deletes the `folder_items` row.

### Default `intention_categories` Seed Mapping
- **`request` (7):** `feelings`, `food`, `people`, `animals`, `objects`, `places`, `body`.
- **`question` (6):** `feelings`, `food`, `people`, `animals`, `objects`, `places`.
- **`preference` (5):** `people`, `animals`, `objects`, `places`, `feelings`.
- **`greeting` & `response`:** Direct expression grids using existing `greetings` / `responses` (`home.*`, `extra:*`) items without an intermediate category step.

---

## 5. Favorites and Folder Design

### Favorites (`favorites` table — reused)
- **Add/Remove:** Existing `toggleFavoriteKey(tileKey)` inserts or deletes by `tile_key`.
- **Duplicate Prevention:** Enforced at SQLite level by `PRIMARY KEY (tile_key)`.
- **Persistence:** Stored in `aac.db` (`favorites`) and included in `exportBackup()`/`importBackup()`, surviving restarts and upgrades.
- **Intention Context:** Optional `default_intention` stores the intention active when starred (nullable; falls back to the item's default intention).

### Folders (`folders` + `folder_items` — new)
- **Create / Rename / Reorder / Hide:** Full CRUD on `folders` (`name_am/en/om/ti`, `icon_path`, `color`, `sort_order`, `is_visible`).
- **Flat Hierarchy:** 1-level folders only (no `parent_id`), preventing deep navigation trees for AAC users.
- **Reusable Membership:** `folder_items` stores `(folder_id, tile_key, sort_order, added_at)` with `PRIMARY KEY (folder_id, tile_key)` to prevent duplicate items per folder.
- **Safe Removal:** Deleting a folder cascades only to `folder_items` (`ON DELETE CASCADE`); deleting a `folder_items` row never touches `items`, `favorites`, or files in `assets/` or `custom_media/`.

---

## 6. Context-Expression Design (`item_context_expressions`)

When `SentenceBuilder.buildForIntention(tile, intention, language)` resolves a tapped tile:
1. Check `item_context_expressions` for `(tile.tileKey, intention)` → use `text_<lang>` and `audio_<lang>` if non-empty.
2. Else check `TileOverride` / `items.sentence_override_<lang>` (when intention matches default template).
3. Else apply the intention grammar template to `tile.displayLabel(lang)` and resolve bundled `audio/<lang>/sent_<hash>.mp3` via `kBundledSentenceAudio`, falling back to word clip or Android TTS.

This keeps `item_context_expressions` sparse (only storing explicit overrides or custom expressions) while preserving 100% compatibility with existing `sent_*.mp3` human recordings.

---

## 7. Migration Sequence (v10 → v11)

1. **Pre-Open Backup (Existing):** `backupDatabaseBeforeMigration(path, targetVersion: 11)` reads SQLite header `user_version` (`10`) and copies `aac.db` (+ `-wal`/`-shm`) to `aac.db.v10.bak` before opening.
2. **Atomic `onUpgrade` (`if (oldVersion < 11)`):** sqflite executes `onUpgrade` inside a single SQLite transaction:
   - Execute `CREATE TABLE IF NOT EXISTS` for `intention_categories`, `item_categories`, `item_context_expressions`, `folders`, `folder_items` and their indexes.
   - Execute `ALTER TABLE favorites ADD COLUMN default_intention TEXT ...` wrapped in `try/catch` for idempotency.
   - Populate `intention_categories` with the 7 Request, 6 Question, and 5 Preference category mappings using `INSERT OR IGNORE` (looked up by `categories.slug`).
   - Backfill `item_categories` using `INSERT OR IGNORE` from existing `items` (`slug` or `'custom:' || id`, `category_id`, `sort_order`), plus any valid category slugs in `also_in_categories`.
3. **Transaction, Rollback & Interrupted-Migration Handling:**
   - Because sqflite wraps `onUpgrade` in a transaction and only updates `PRAGMA user_version = 11` on commit, any crash or error rolls back all DDL/DML automatically, leaving the database cleanly at v10.
   - On next launch, `onUpgrade(10 → 11)` retries safely (all statements use `IF NOT EXISTS` and `INSERT OR IGNORE`).
   - If the database file were corrupted externally, `aac.db.v10.bak` remains untouched on disk for recovery, and `main.dart` falls back to `InMemoryRepository` so the communicator is never blocked.

---

## 8. Data Preservation & Integrity Rules

### What Must Be Preserved Untouched
- All existing `categories.id`, `subcategories.id`, `items.id`, `items.slug`, and `is_custom = 1` rows.
- All `symbol_path`, `image_path`, `audio_path`, and `audio_{am,en,om,ti}` paths (bundled `assets/` and `<appDocs>/custom_media/`).
- All `favorites`, `recent_tiles`, `communicator_tile_prefs`, `user_layouts`, `saved_sentences`, `word_transitions`, and `settings` rows (including `edit_pin`, `communicator_tile_overrides_v1`, auth/trial/subscription keys).

### Integrity Rules
| Risk | Enforcement Mechanism |
|---|---|
| Invalid category/folder FKs | `PRAGMA foreign_keys = ON` + `REFERENCES categories(id) ON DELETE CASCADE` / `REFERENCES folders(id) ON DELETE CASCADE`. |
| Invalid intention string | SQLite `CHECK (intention IN ('greeting','response','request','question','preference'))`. |
| Duplicate category-item / folder-item / favorite | Composite `PRIMARY KEY (tile_key, category_id)`, `PRIMARY KEY (folder_id, tile_key)`, and `PRIMARY KEY (tile_key)` on `favorites`. |
| Broken asset references | Validate bundled paths via `AssetRegistry.isValidRelativeAssetPath()` / `hasBundledAsset()` and custom files via `File.existsSync()` before saving; never overwrite valid paths with empty strings. |
| Accidental deletion of reusable items | Removing an item from a folder or category deletes only the join row (`folder_items` / `item_categories`). Seeded items (`is_custom = 0`) can only be hidden (`is_hidden = 1`), never deleted. |
| Physical asset safety | Removing folder/category/favorite associations **never** deletes files in `assets/` or `custom_media/`. Custom media deletion occurs only on explicit `deleteCustomWord()` after verifying no other record or `TileOverride` references the path. |

---

## 9. Data-Access Method Mapping (`Repository` & `TileRepository`)

| Class / File | Action | Methods |
|---|---|---|
| `Repository` (`lib/data/repository.dart`) | **Reuse** | `categories()`, `items()`, `getItem()`, `allItems()`, `getFavoriteKeys()`, `setFavoriteOrder()`, `recordRecentTile()`, `getRecentTileEntries()`, `clearRecentTiles()`, `getCommunicatorTilePrefs()`, `setTileHidden()`, `saveCommunicatorCategoryOrder()`, `loadSettings()`, `saveSetting()`, `getSetting()`. |
| `Repository` (`SqliteRepository` & `InMemoryRepository`) | **Extend** | `toggleFavoriteKey(tileKey, {String? defaultIntention})`, `saveCustomWord()` (also syncs `item_categories` & optional `item_context_expressions`), `deleteCustomWord()` (cleans up `item_categories`, `folder_items`, `item_context_expressions`), `exportBackup()` / `importBackup()` (include `folders`, `folder_items`, `intention_categories`, `item_categories`, `item_context_expressions` with backward-compatible v1 import). |
| `Repository` (`SqliteRepository` & `InMemoryRepository`) | **Create** | `getIntentionCategories(String intention, {bool includeHidden})`, `updateIntentionCategoryOrder(String intention, List<int> categoryIds)`, `setIntentionCategoryVisible(String intention, int categoryId, bool visible)`, `setItemCategories(String tileKey, List<int> categoryIds)`, `getItemCategoryIds(String tileKey)`, `getContextExpressions(String tileKey)`, `saveContextExpression(...)`, `deleteContextExpression(tileKey, intention)`, `getFolders({bool includeHidden})`, `saveFolder(CommunicationFolder)`, `deleteFolder(int folderId)`, `getFolderTileKeys(int folderId)`, `addTileToFolder(int folderId, String tileKey)`, `removeTileFromFolder(int folderId, String tileKey)`, `reorderFolderTiles(int folderId, List<String> tileKeys)`. |
| `TileRepository` (`lib/data/tile_repository.dart`) | **Reuse** | `preload()`, `getTileOverrides()`, `saveTileOverride()`, `resetTileOverride()`, `getFixedBottomBarTiles()`, `recordRecent()`, `toggleFavorite()`, `setTileHidden()`. |
| `TileRepository` | **Extend** | `getSearchableTiles()` (include folder/category metadata), `getFavoriteTiles()` (carry `defaultIntention`). |
| `TileRepository` | **Create** | `getCategoriesForIntention(CommunicationIntention, {bool includeHidden})`, `getTilesForIntentionCategory(CommunicationIntention, String categorySlug, {bool includeHidden})`, `getFoldersWithCounts({bool includeHidden})`, `getTilesForFolder(int folderId, {bool includeHidden})`, `getContextExpressionFor(String tileKey, CommunicationIntention)`. |

---

## 10. Migration Testing Plan (For Phase 5 Implementation)

1. **Fresh Install Test (v11 `onCreate`):** Open empty DB → verify all 15 tables, indexes, `intention_categories` (7 Request, 6 Question, 5 Preference), and `item_categories` backfill succeed with `PRAGMA foreign_key_check` returning 0 violations.
2. **v10 → v11 Upgrade Preservation Test:** Seed a real v10 DB with custom items (`is_custom = 1` + custom media paths), `favorites`, `recent_tiles`, `communicator_tile_prefs`, `edit_pin`, and `communicator_tile_overrides_v1` → upgrade to v11 → verify `.v10.bak` was created, all v10 rows & media paths are identical, `item_categories` is backfilled, and no data is lost.
3. **Constraint & Integrity Tests:** Verify duplicate `(folder_id, tile_key)`, duplicate `(tile_key, category_id)`, duplicate `favorites.tile_key`, and invalid `intention` values are rejected by SQLite; verify deleting a folder removes `folder_items` rows without deleting `items` or media files.
4. **Backup/Restore Parity Test:** Export backup from v11 (including folders, folder items, context expressions) → import into fresh v11 DB → verify full restoration; also import a legacy v10 backup JSON into v11 DB to confirm backward compatibility.
5. **InMemoryRepository Parity Test:** Run the same folder/intention/context-expression contract tests against both `SqliteRepository` and `InMemoryRepository`.
