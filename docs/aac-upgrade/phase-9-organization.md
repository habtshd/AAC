# Phase 9 — Favorites, Offline Search and Folder Organization Report

## 1. Summary

Phase 9 connects persistent SQLite-backed **Favorites**, **Amharic Offline Search**, and **Caregiver-Managed Folder Organization** directly to the existing Main Hub, Riverpod providers, and Phase 6 communication engine without redesigning the SQLite v11 database or duplicating items or physical assets.

---

## 2. Organization Workflow

```mermaid
flowchart TD
    A["Local SQLite v11 Library"] --> B["Offline Search (CommunicatorPageKind.search)"]
    A --> C["Favorites (hub_tile_favorites)"]
    A --> D["Folders Tab (favorites_tab_folders)"]

    B --> E["Matching CommunicationTiles (Original Identities)"]
    C --> E
    D --> F["Folder Items (CommunicatorPageKind.folderItems)"]
    F --> E

    E --> G["handleSpeakTile -> Phase 6 Communication Engine"]
    G --> H["Amharic Message Bar"]
    H --> I["Offline Speech Output"]

    D -->|Edit Mode| J["Manage Folders (CategoryManagementScreen)"]
    J --> K["Reuse Existing Items Across Folders"]
    K --> D

    E --> L["Favorite Toggle (fav_btn_<tileKey>)"]
    L --> C
```

---

## 3. Favorites Implementation

- **All five communication intentions supported:** Favorites can be toggled via `fav_btn_<tileKey>` across Greeting, Response, Request, Question, and Preference screens, as well as from Offline Search and Folder browsing views.
- **SQLite persistence & duplicate prevention:** Uses the v11 `favorites` table (`tile_key TEXT PRIMARY KEY`, `default_intention`, `sort_order`, `created_at`) via `Repository.toggleFavoriteKey(...)` and `Repository.getFavoriteRecords()`, preventing duplicate rows (`PRIMARY KEY` constraint verified) and preserving favorites and their `default_intention` across app restarts.
- **Immediate UI sync & selection:** Toggling a favorite bumps `tileDataVersionProvider` and refreshes `communicatorFavoritesProvider` and `communicatorFavoriteRecordsProvider`. Selecting a favorite inside `hub_tile_favorites` invokes `handleSpeakTile(...)` using its stored `default_intention` (or inferred intention) without duplicating the item record.

---

## 4. Offline Search Implementation

- **Search entry point:** Added `communicator_open_search_btn` on the Main Hub top bar inside `CommunicatorSentenceBar` ([lib/ui/communicator_widgets.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_widgets.dart)), wrapped cleanly on compact portrait screens (`isCompactHeader`) so zero overflow occurs even at `360x640` with `1.5x` text scale.
- **Local SQLite & repository query ([lib/data/repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/repository.dart) & [lib/data/tile_repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/tile_repository.dart)):**
  - Added `Repository.searchContextExpressions(String query)` querying `item_context_expressions` via parameterized `LIKE ... ESCAPE '\'` against `text_am`, `text_en`, `text_om`, and `text_ti`.
  - Added `OfflineSearchResult` and `TileRepository.searchOffline(String query, {bool includeHidden = false})`, matching Unicode Amharic text (exact, prefix, and substring), localized item labels, sentence overrides, contextual expressions, and category names (`categories.name_am`, `name_en`, `name_om`, `name_ti`, `slug` + `category_items` links), deduplicating by original `tileKey` and ranking exact/prefix matches first.
- **Search UI (`_OfflineSearchView` in [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart)):**
  - Displays clean Amharic search input (`offline_search_input`), clear button, matched category chips (`search_matched_cat_<slug>`), and matching item cards (`search_result_tile_<tileKey>`) with original images, Amharic labels, favorite controls, direct selection into `handleSpeakTile`, and localized empty-state prompts (`offline_search_prompt_text`, `offline_search_empty_text`).

---

## 5. Folder Organization

- **Data reuse without duplication:** Uses the v11 `folders` and `folder_items` tables (`PRIMARY KEY(folder_id, tile_key)` with `ON DELETE CASCADE` on folder deletion) without touching physical assets or underlying `items` records. Removing an item from one folder leaves both the item and its membership in other folders intact; deleting a folder preserves all items and bundled image/audio files.
- **Caregiver CRUD & Child Mode browsing:**
  - Caregiver creation, renaming, item association, and safe deletion live in `CategoryManagementScreen(initialTab: 'folders')` (also reachable via `folders_manage_btn` when `editMode == true`).
  - Users browse visible folders under Main Hub → **Favorites** → **Folders** (`favorites_tab_folders` -> `folders_browser_grid` -> `folder_browser_tile_<id>`) and tap any folder (`CommunicatorPageKind.folderItems`) to view and speak its items using the Phase 6 communication engine.

---

## 6. Database Methods & Riverpod Changes

### Database / Repository Methods
- **Reused:** `toggleFavoriteKey`, `getFavoriteRecords`, `getFolders`, `saveFolder`, `deleteFolder`, `getFolderItems`, `addTileToFolder`, `removeTileFromFolder`, `getTilesForFolder`, `getTileKeysForCategory`, `getSearchableTiles`.
- **Added:**
  - `Repository.searchContextExpressions(String query)` (implemented on `SqliteRepository` and `InMemoryRepository`)
  - `TileRepository.searchOffline(String query, {bool includeHidden = false})` + `OfflineSearchResult`

### Riverpod Providers ([lib/providers.dart](file:///c:/Users/habts/Downloads/AAc/lib/providers.dart) & [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart))
- Added `offlineSearchQueryProvider` (`StateProvider<String>`)
- Added `offlineSearchResultsProvider` (`FutureProvider<OfflineSearchResult>`) watching `tileDataVersionProvider`, `offlineSearchQueryProvider`, and `editMode`
- Added `communicationFoldersProvider` (`FutureProvider<List<CommunicationFolder>>`) watching `tileDataVersionProvider` and `editMode`
- Added `folderTilesProvider` (`FutureProvider.family<List<CommunicationTile>, int>`) watching `tileDataVersionProvider` and `editMode`
- Updated `communicatorSearchTilesProvider` to watch `tileDataVersionProvider`

---

## 7. Files Created and Modified

### Created
- [test/phase9_organization_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase9_organization_test.dart)
- [docs/aac-upgrade/phase-9-organization.md](file:///c:/Users/habts/Downloads/AAc/docs/aac-upgrade/phase-9-organization.md)

### Modified
- [lib/data/repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/repository.dart)
- [lib/data/tile_repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/tile_repository.dart)
- [lib/providers.dart](file:///c:/Users/habts/Downloads/AAc/lib/providers.dart)
- [lib/ui/communicator_widgets.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_widgets.dart)
- [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart)

---

## 8. Actual Verification Results

### Static Analysis
Executed after the final edit:
```powershell
flutter analyze lib/data/repository.dart lib/data/tile_repository.dart lib/providers.dart lib/ui/communicator_widgets.dart lib/ui/communicator_screen.dart test/phase9_organization_test.dart
```
- **0 errors**, **0 warnings** (`3` pre-existing Flutter v3.47+ `deprecated_member_use` `info` notices for `package:flutter/material.dart`).

### Automated Tests (`flutter test`)
Executed after the final edit across the full test suite:
- **Result:** **`216 / 216` tests passed** (`FULL_TEST_EXIT=0`), including all 4 new Phase 9 tests in [test/phase9_organization_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase9_organization_test.dart) (SQLite close/reopen restart persistence, duplicate favorite `PRIMARY KEY` enforcement, Amharic exact/partial/category/contextual expression search, empty states, multi-folder item reuse without item duplication, safe folder deletion preserving assets, and UI Favorites/Search/Folders flows) and all responsive `360x640 @ 1.5x` tests.

---

## 9. Remaining Limitations

- Folder organization uses single-level folders as approved in Phase 4 (`folders` table without parent nesting).
- Searching directly from the Main Hub top bar uses live dropdown suggestions (`searchableTiles`) for immediate word picking, while category/context-aware Amharic search and empty-state feedback are provided inside the dedicated Offline Search screen (`Search` button on Main Hub).
