# Phase 8 — Caregiver Mode and Content Management Report

## 1. Summary

Phase 8 implements offline Caregiver Mode and local AAC content management directly inside the existing Flutter, Riverpod, and SQLite v11 application while preserving Child Mode simplicity, existing speech/message-building behavior, and bundled image/audio assets.

---

## 2. Caregiver Mode Implementation

### Entry, Exit, and Child Mode Isolation
- **Child Mode isolation:** In normal mode (`editMode == false`), destructive editing controls, edit badges, and caregiver management triggers remain hidden from Child Mode (`hub_tile_greeting`, `hub_tile_response`, `hub_tile_request`, `hub_tile_question`, `hub_tile_preference`, `hub_tile_favorites`, message bar, and Yes/No/Help bar behave identically).
- **PIN-gated access:** Settings (`communicator_settings_button` in [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart)) reuses the existing caregiver PIN dialog (`editPinProvider` / `communicator_pin_ok`) before opening `CommunicatorSettingsScreen`, which provides the **`Open Caregiver Dashboard`** action (`Key('settings_open_caregiver_dashboard')`) in [lib/ui/communicator_settings_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_settings_screen.dart). When `editMode` is already unlocked, `editBanner` in `CommunicatorScreen` also exposes a **`Dashboard`** button (`Key('edit_bar_caregiver_dashboard')`).
- **Caregiver Dashboard ([lib/ui/caregiver_dashboard_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/caregiver_dashboard_screen.dart)):** Provides all 7 caregiver destinations:
  1. `Manage Categories` (`Key('caregiver_card_categories')`) -> `CategoryManagementScreen(initialTab: 'categories')`
  2. `Manage Communication Items` (`Key('caregiver_card_items')`) -> `ItemManagementScreen()`
  3. `Manage Images` (`Key('caregiver_card_images')`) -> `ItemManagementScreen(initialFocus: 'image')`
  4. `Manage Audio` (`Key('caregiver_card_audio')`) -> `ItemManagementScreen(initialFocus: 'audio')`
  5. `Edit Amharic Text` (`Key('caregiver_card_amharic_text')`) -> `ItemManagementScreen(initialFocus: 'amharic_text')`
  6. `Content Organization` (`Key('caregiver_card_organization')`) -> `CategoryManagementScreen(initialTab: 'folders')`
  7. `Preview Child Mode` (`Key('caregiver_card_preview_child')`) -> disables `editMode` (`setEditMode(false)`), increments `tileDataVersionProvider`, and pops back to the Child Mode Main Hub.
- **Long-press editing:** In [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart), `CommunicatorTileCard` in `_CategoryItemGrid` and direct-intention views triggers `openTileEditActions(...)` on `onLongPress` when `editMode == true` (while preserving single-tap Child Mode selection and keeping dedicated dashboard management primary).

---

## 3. Caregiver Workflow

```mermaid
flowchart TD
    A["Main Hub"] --> B["PIN-Gated Settings / Edit Bar"]
    B --> C["Caregiver Dashboard"]

    C --> D["CategoryManagementScreen"]
    C --> E["ItemManagementScreen"]

    D --> F["Categories (Create / Reorder / Hide / Remove) & Folders CRUD"]
    E --> G["Item Editor (Create / View / Update / Safe Delete)"]

    G --> H["Amharic Text & Context Expressions"]
    G --> I["Existing Image Picker"]
    G --> J["Existing Audio Picker"]

    F --> K["Validate Input"]
    H --> K
    I --> K
    J --> K

    K --> L["Persist to SQLite v11 via Repository"]
    L --> M["Bump tileDataVersionProvider & Invalidate Providers"]
    M --> N["Preview Child Mode"]
```

---

## 4. Category CRUD & Content Organization (`CategoryManagementScreen`)

Implemented in [lib/ui/category_management_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/category_management_screen.dart):
- **Intention filter:** Supports **Request** (`feelings`, `food`, `people`, `animals`, `objects`, `places`, `body`), **Question** (`feelings`, `food`, `people`, `animals`, `objects`, `places`), and **Preference** (`people`, `animals`, `objects`, `places`, `feelings`) while keeping **Greeting** and **Response** expressions intact.
- **Create / Update:** `_CategoryEditorDialog` (`StatefulWidget` managing `TextEditingController` disposal safely) validates non-empty `nameAm`, prevents duplicate `nameAm` within an intention, selects an existing bundled image via `showExistingImagePicker`, and persists via `Repository.saveCategory(cat, intention: ...)`.
- **Visibility & Ordering:** Toggles per-intention category visibility (`setIntentionCategoryVisible`) and moves ordering up/down (`updateIntentionCategoryOrder`).
- **Safe Remove:** Confirmation dialog shows the count of linked communication items and removes only the `intention_categories` mapping via `Repository.removeCategoryFromIntention(...)`, preserving reusable items and physical assets.
- **Folders CRUD (`initialTab: 'folders'`):** `_FolderEditorDialog` creates/edits folders (`saveFolder`), manages folder items (`addTileToFolder` / `removeTileFromFolder`), and safely deletes folders (`deleteFolder`) while preserving underlying items and physical assets.

---

## 5. Communication Item CRUD & Amharic Editor (`ItemManagementScreen`)

Implemented in [lib/ui/item_management_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/item_management_screen.dart):
- **Browse & Search:** Lists all searchable communication items (including hidden/custom items) with existing symbol preview, Amharic/English labels, slug, and audio availability status.
- **Create & Update (`_ItemEditorPage`):**
  - **Amharic Label & Optional English Label:** Preserves original Amharic Unicode text verbatim without automatic translation or rewriting. Validates non-empty Amharic label.
  - **Contextual Expressions:** Dedicated per-intention Amharic inputs for `greeting`, `response`, `request`, `question`, and `preference`, persisted in `context_expressions` via `saveContextExpression` / `deleteContextExpression`.
  - **Multi-Category Reuse:** `FilterChip` selectors assign one communication item across multiple categories via `setItemCategories(tileKey, ids)` without duplicating the item record or physical asset files.
  - **Visibility:** Hidden/Visible toggle updates `setTileHidden` and persists across restarts.
  - **Cancel Safety:** Cancelling discards edits without mutating SQLite or provider state.
- **Safe Delete:**
  - Confirmation dialog explains the scope before committing.
  - Custom items call `deleteCustomWord(customId, deleteMediaFiles: false)` so physical image/audio files are never deleted.
  - Built-in seed items are safely hidden via `setTileHidden(..., true)` rather than destructively deleting seed rows.

---

## 6. Existing Asset Selection (`caregiver_asset_picker.dart`)

Implemented in [lib/ui/caregiver_asset_picker.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/caregiver_asset_picker.dart):
- **`showExistingImagePicker`:** Lists bundled image assets from `AssetRegistry.listBundledImages()`, filters offline by filename/path, renders visual thumbnails via `AacSymbol`, and returns the selected relative asset path (`symbols/...`).
- **`showExistingAudioPicker`:** Lists bundled audio files from `AssetRegistry.listBundledAudio(language)` (`audio/am/...`, etc.), previews playback via `AudioService.playSinglePath(path, displayLabel: fileName, languageOverride: language)`, and returns the selected relative audio path.
- Strictly forbids downloading, generating, renaming, moving, or deleting physical asset files.

---

## 7. Database & Riverpod Integration

- **Repository extensions ([lib/data/repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/repository.dart)):**
  - Added `saveCategory(Category category, {String? intention})` and `removeCategoryFromIntention(String intention, int categoryId)` across `Repository`, `SqliteRepository` (transactional, enforcing non-empty `nameAm`, per-intention duplicate `nameAm` prevention, and FK safety), and `InMemoryRepository`.
- **Category & Tile Override Compatibility ([lib/data/tile_repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/tile_repository.dart) & [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart)):**
  - Included `tile.communicatorCategory == categorySlug` in `getTilesForIntentionCategory` so custom items added for a category appear under their intention category grid immediately.
  - Added `communicatorTileOverridesProvider` in `CommunicatorScreen` so Main Hub tile overrides (`home_cat:<slug>`) render updated labels, images, and `Edited` badges on `_buildMainHubGrid`.
  - Updated `handleSpeakTile` in `CommunicatorScreen` to update `communicatorSentenceProvider` immediately upon resolved selection and dispatch speech via `unawaited(...)` so Child Mode sentence bar updates never stall behind audio playback completion.
- **Provider Refresh:** Every caregiver save/delete bumps `tileDataVersionProvider` and invalidates `intentionCategoriesProvider`, `intentionDirectTilesProvider`, `intentionCategoryTilesProvider`, `communicationEngineProvider`, and `communicatorTileOverridesProvider`, ensuring Child Mode refreshes immediately.

---

## 8. Files Modified and Created

### Created
- [lib/ui/caregiver_asset_picker.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/caregiver_asset_picker.dart)
- [lib/ui/caregiver_dashboard_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/caregiver_dashboard_screen.dart)
- [lib/ui/category_management_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/category_management_screen.dart)
- [lib/ui/item_management_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/item_management_screen.dart)
- [test/phase8_caregiver_management_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase8_caregiver_management_test.dart)
- [docs/aac-upgrade/phase-8-caregiver-management.md](file:///c:/Users/habts/Downloads/AAc/docs/aac-upgrade/phase-8-caregiver-management.md)

### Modified
- [lib/data/repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/repository.dart)
- [lib/data/tile_repository.dart](file:///c:/Users/habts/Downloads/AAc/lib/data/tile_repository.dart)
- [lib/ui/communicator_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_screen.dart)
- [lib/ui/communicator_settings_screen.dart](file:///c:/Users/habts/Downloads/AAc/lib/ui/communicator_settings_screen.dart)
- Legacy UI test files updated minimally to target the Phase 7 Main Hub keys (`hub_tile_*`, `category_tile_*`, `intention_categories_grid_*`) and `CommunicatorRoute(slug: 'phrases', ...)`:
  - [test/phase4_communicator_screens_and_responsive_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase4_communicator_screens_and_responsive_test.dart)
  - [test/phase5_settings_custom_words_and_flows_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase5_settings_custom_words_and_flows_test.dart)
  - [test/phase2_asset_intelligence_test.dart](file:///c:/Users/habts/Downloads/AAc/test/phase2_asset_intelligence_test.dart)
  - [test/amharic_grammar_prediction_test.dart](file:///c:/Users/habts/Downloads/AAc/test/amharic_grammar_prediction_test.dart)
  - [test/universal_tile_edit_test.dart](file:///c:/Users/habts/Downloads/AAc/test/universal_tile_edit_test.dart)

---

## 9. Verification Results

### Static Analysis
Executed after the final edit:
```powershell
flutter analyze lib/data/repository.dart lib/data/tile_repository.dart lib/ui/caregiver_asset_picker.dart lib/ui/category_management_screen.dart lib/ui/item_management_screen.dart lib/ui/caregiver_dashboard_screen.dart lib/ui/communicator_settings_screen.dart lib/ui/communicator_screen.dart lib/ui/communicator_widgets.dart test/phase8_caregiver_management_test.dart
```
- **0 errors**, **0 warnings** (`8` pre-existing Flutter v3.47+ `deprecated_member_use` `info` notices for `package:flutter/material.dart`).

### Automated Tests (`flutter test`)
Executed after the final edit across the entire test suite:
- **Result:** **`212 / 212` tests passed** (`FULL_TEST_EXIT=0`).
- Covers Phase 8 Caregiver Dashboard PIN entry/exit, 7 dashboard cards, Preview Child Mode, Category validation & CRUD preserving reusable items, Folder creation, Item CRUD with bundled image & audio selection, Amharic text & contextual expressions, multi-category reuse without item duplication, cancel rollback, safe delete preserving physical assets, Child Mode refresh, plus all Phase 1–7 database, communication engine, responsive, audio, and accessibility test suites.

---

## 10. Remaining Limitations

- Caregiver Mode only exposes bundled existing image and audio assets (by design in Phase 8); recording new caregiver voice clips inside `_ItemEditorPage` remains deferred to custom-word creation (`CustomWordFormScreen`) or future phases.
- Reordering items within a category is supported via `Item` `sortOrder` edits and database queries, while drag-and-drop grid reordering in Child Mode was kept out of scope to keep Child Mode targets stable.
