# Phase 5 — Database and Data-Model Implementation Report

**Design Spec:** `docs/aac-upgrade/phase-4-database-design.md`  
**Scope:** Additive SQLite v10 → v11 schema, Dart data models, `Repository` / `SqliteRepository` / `InMemoryRepository` / `TileRepository` methods, backup/restore parity, and isolated SQLite copy migration tests. No UI screens, `SentenceBuilder`, `providers.dart`, or assets were modified.

---

## 1. Tables and Columns Added or Modified

| Table / Object | Change | Purpose & Constraints |
|---|---|---|
| `favorites` | Added `default_intention TEXT CHECK (default_intention IS NULL OR default_intention IN ('greeting','response','request','question','preference'))` | Preserves optional intention context per favorite without duplicating `tile_key` PK. |
| `intention_categories` *(new)* | `PRIMARY KEY (intention, category_id)`, `FK category_id → categories(id) ON DELETE CASCADE`, `CHECK` on `intention`, index `idx_intention_categories_order` | Maps `request` (7), `question` (6), and `preference` (5) to existing `categories` with per-intention `sort_order` and `is_visible`. |
| `item_categories` *(new)* | `PRIMARY KEY (tile_key, category_id)`, `FK category_id → categories(id) ON DELETE CASCADE`, index `idx_item_categories_cat` | Many-to-many link enabling one canonical `tile_key` to belong to multiple categories without duplicating `items` rows or asset files. |
| `item_context_expressions` *(new)* | `PRIMARY KEY (tile_key, intention)`, `CHECK` on `intention`, `text_{am,en,om,ti}`, `audio_{am,en,om,ti}`, `is_custom_override` | Sparse per-intention text and audio overrides preserving original Amharic items. |
| `folders` *(new)* | `id INTEGER PRIMARY KEY AUTOINCREMENT`, `name_{am,en,om,ti}`, `icon_path`, `color`, `intention CHECK (...)`, `sort_order`, `is_visible`, `created_at` | Flat caregiver-created folders. |
| `folder_items` *(new)* | `PRIMARY KEY (folder_id, tile_key)`, `FK folder_id → folders(id) ON DELETE CASCADE`, index `idx_folder_items_folder` | Many-to-many reusable tile membership per folder; deleting a folder cascades only to `folder_items`. |

---

## 2. Database Version & Migration Details

- **Version Change:** `kCurrentDatabaseVersion` incremented from `10` to `11` in `lib/data/database.dart`.
- **Pre-Migration Backup:** `backupDatabaseBeforeMigration()` reads SQLite header `user_version` (`10`) and copies `aac.db` (+ `-wal`/`-shm`) to `aac.db.v10.bak` before opening.
- **Migration Sequence (`if (oldVersion < 11)`):**
  1. Executes `_createV11Schema(db)` (`CREATE TABLE IF NOT EXISTS` + `CREATE INDEX IF NOT EXISTS`).
  2. Executes `ALTER TABLE favorites ADD COLUMN default_intention ...` inside `try/catch` for idempotency.
  3. Runs `_ensureV11Mappings(db)` using `INSERT OR IGNORE`:
     - Populates `intention_categories` from `kDefaultIntentionCategorySlugs` (`request`: 7, `question`: 6, `preference`: 5).
     - Backfills `item_categories` from every existing `items` row (`slug` or `'custom:$id'`) and valid `also_in_categories` entries.
- **Transaction & Failure Safety:** `onUpgrade` executes inside a SQLite transaction; any mid-migration failure rolls back DDL/DML and leaves `PRAGMA user_version` at `10`, allowing clean retry on next launch.

---

## 3. Models Created or Modified (`lib/data/models.dart`)

- **`CommunicationIntention` (enum):** `greeting`, `response`, `request`, `question`, `preference` with `key`, `validKeys`, and `tryParse(String?)`.
- **`IntentionCategory`:** `intention`, `categoryId`, `sortOrder`, `isVisible`, `fromMap`, `toMap`.
- **`ContextExpression`:** `tileKey`, `intention`, `text{Am,En,Om,Ti}`, `audio{Am,En,Om,Ti}`, `isCustomOverride`, `textFor()`, `audioFor()`, `validate()`, `fromMap`, `toMap`.
- **`CommunicationFolder`:** `id`, `name{Am,En,Om,Ti}`, `iconPath`, `intention`, `color`, `sortOrder`, `isVisible`, `createdAt`, `primaryName()`, `validate()`, `copyWith()`, `fromMap`, `toMap`.
- **`FolderItem`:** `folderId`, `tileKey`, `sortOrder`, `addedAt`, `fromMap`, `toMap`.
- **`FavoriteRecord`:** `tileKey`, `sortOrder`, `createdAt`, `defaultIntention`, `fromMap`, `toMap`.

---

## 4. Database & Repository Methods Implemented

- **`Repository` / `SqliteRepository` / `InMemoryRepository` (`lib/data/repository.dart`):**
  - Intentions & categories: `getCategoriesForIntention()`, `updateIntentionCategoryOrder()`, `setIntentionCategoryVisible()`, `getItemCategoryIds()`, `setItemCategories()`, `getTileKeysForCategory()`.
  - Context expressions: `getContextExpression()`, `getContextExpressions()`, `saveContextExpression()`, `deleteContextExpression()`.
  - Favorites: extended `toggleFavoriteKey(tileKey, {defaultIntention})` and added `getFavoriteRecords()`.
  - Folders: `getFolders()`, `saveFolder()`, `deleteFolder()`, `getFolderItems()`, `addTileToFolder()`, `removeTileFromFolder()`, `reorderFolderTiles()`.
  - Lifecycle parity: updated `saveCustomWord()`, `deleteCustomWord()`, `resetAllData()`, `exportBackup()` (retained `'version': 1` for backward compatibility while adding optional v11 collections), and `importBackup()`.
- **`TileRepository` (`lib/data/tile_repository.dart`):**
  - Added `getIntentions()`, `getCategoriesForIntention()`, `getTilesForIntentionCategory()`, `getContextExpressionFor()`, `getContextExpressionsForTile()`, `getFolders()`, `getTilesForFolder()`, `getFavoriteRecords()`, and extended `toggleFavorite()`.

---

## 5. Files Changed

- `lib/data/models.dart` (modified — added v11 models)
- `lib/data/database.dart` (modified — bumped to v11, `_createV11Schema`, `_ensureV11Mappings`)
- `lib/data/repository.dart` (modified — v11 `Repository`, `SqliteRepository`, and `InMemoryRepository` methods & backup parity)
- `lib/data/tile_repository.dart` (modified — v11 `TileRepository` accessors)
- `test/phase2_database_and_tile_repository_test.dart` (modified — checked `kCurrentDatabaseVersion` instead of hardcoded `10`)
- `test/phase5_database_and_models_test.dart` (created — isolated SQLite copy migration, integrity, constraint, folder, favorite, context-expression, rollback recovery, and backup round-trip tests)

---

## 6. Backup, Preservation & Test Results

- **Safety:** All SQLite migration tests ran against isolated temporary database copies via Python `sqlite3` with real transactions and `PRAGMA foreign_keys = ON`. No original database or bundled assets were modified or deleted.
- **`flutter analyze` on Phase 5 files (`lib/data/{models,database,repository,tile_repository}.dart`, `test/{phase5_database_and_models,phase2_database_and_tile_repository}_test.dart`):** `No issues found!` (exit code `0`).
- **Full `flutter analyze`:** `34 issues found` — all 34 are pre-existing Flutter SDK `deprecated_member_use` `info` notices on `'package:flutter/material.dart'` in UI/test files (`0` errors, `0` warnings).
- **`flutter test test/phase5_database_and_models_test.dart test/phase2_database_and_tile_repository_test.dart`:** `9/9` tests passed.
- **Full `flutter test`:** **196/196 tests passed** (exit code `0`).

---

## 7. Remaining Problems / Notes for Phase 6

- `SentenceBuilder` (`lib/services/sentence_builder.dart`) does not yet consume `ContextExpression` / `CommunicationIntention` (planned for Phase 6 / Communication Engine).
- Child Mode UI (`CommunicatorScreen`) and Caregiver CRUD UI (`FolderManagementScreen`, `CaregiverDashboardScreen`, `CustomWordFormScreen` multi-category/intention support) remain untouched until the UI & workflow phases.
