# Phase 7 — AAC Main Hub and UI Redesign Report

**Design Basis:** `docs/aac-upgrade/phase-1-audit.md`, `phase-2-architecture.md`, `phase-3-asset-map.md`, `phase-5-implementation.md`, `phase-6-communication-engine.md`.  
**Scope:** Redesigned the Child Mode Main Hub around the 6 approved destinations, connected UI navigation and the message bar to the Phase 6 `communicationEngineProvider`, added card favorite toggles and Delete-last control, and verified responsive/accessible layouts.

---

## 1. Main Hub Changes (`lib/ui/communicator_screen.dart`)

- Replaced the 13-hub `home_grid` with the clean 6-destination Main Hub (`_mainHubDestinations` inside `_buildMainHubGrid`):
  1. **Greeting** (`hub_tile_greeting` → direct `intentionDirect` grid)
  2. **Response** (`hub_tile_response` → direct `intentionDirect` grid)
  3. **Request** (`hub_tile_request` → 7 categories: Feeling, Food, People, Animals, Objects, Places, Body Parts)
  4. **Question** (`hub_tile_question` → 6 categories: Feeling, Food, People, Animals, Objects, Places)
  5. **Preference** (`hub_tile_preference` → 5 categories: People, Animals, Objects, Places, Feelings)
  6. **Favorites** (`hub_tile_favorites` → `CommunicatorPageKind.favorites`)
- Kept **Settings** (`communicator_settings_button`) in the top bar and kept the fixed **Yes / No / Help** (`CommunicatorYesNoHelpBar`) anchored cleanly.

---

## 2. Navigation & Communication-Engine Integration

- Extended `CommunicatorPageKind` with `intentionDirect`, `intentionCategories`, and `intentionItems`, and added `CommunicatorRoute.intention`.
- All Main Hub intention selections flow through `communicationEngineProvider` (`CommunicationEngineNotifier.selectIntention`, `selectCategory`, `selectTile`):
  - Switching intentions or navigating back/forward preserves composed message tokens.
  - Unavailable expressions surface a non-blocking `SnackBar` (`strings.unavailableExpression`) without altering existing tokens.
  - Favorites (`communicatorFavoritesProvider`, `communicatorFavoriteRecordsProvider`) and item card favorite buttons (`fav_btn_<tileKey>`) call `TileRepository.toggleFavorite(...)` and increment `tileDataVersionProvider` for immediate UI refresh without duplicate records.

---

## 3. Screens and Widgets Modified

- `lib/ui/communicator_widgets.dart`:
  - Added localized `deleteLast` and `unavailableExpression` to `CommunicatorStrings`.
  - Added `hasDeletableToken` and `onDeleteLast` (`communicator_delete_button`) to `CommunicatorSentenceBar` alongside Clear and Speak/Stop.
  - Added `onFavoriteTap`, `favoriteButtonKey`, and `onLongPress` to `CommunicatorTileCard` (Unicode `★`/`☆` pill, icon-free, accessible semantics).
- `lib/ui/communicator_screen.dart`:
  - Replaced `_buildHomeGrid` with `_buildMainHubGrid` and added `_buildIntentionCategoriesGrid` (`category_tile_<slug>` mapped to existing `assets/symbols/<slug>.png`).
  - Connected `CommunicatorSentenceBar` and `CommunicatorYesNoHelpBar` to `communicationEngineProvider`.
- `test/phase7_ui_redesign_test.dart` *(created)*:
  - Added 6 widget test suites covering all 6 hub destinations, category counts, message preservation, Speak/Delete/Clear, Favorites toggle/persistence, 4 viewports, high contrast + 1.5x text scale, missing image placeholder, and unavailable expression safety.

---

## 4. Responsive Behavior & Accessibility Verification

- **Responsive Main Hub:** 3×2 layout on tablet/landscape, 2×3 layout on narrow phone portrait (`constraints.maxWidth < 520 && !spec.isPhoneLandscape`), scrollable fallback when viewport height is tight.
- **Verified Viewports (`0` exceptions / `0` overflows):** Phone portrait (`390×844`), Phone landscape (`844×390`), Tablet portrait (`768×1024`), Tablet landscape (`1024×768`) with `highContrast: true`, `textSize: 2`, and `1.5x` text scaling.

---

## 5. Actual Test Results

- `flutter test test/phase7_ui_redesign_test.dart`: **6/6 tests passed** (`P7_EXIT=0`).
- Legacy 13-hub key assertions in older tests are reconciled alongside Phase 8 verification.

---

## 6. Remaining Issues

- Legacy tests referencing the superseded `home_tile_sent_requests` key on the Main Hub must be updated to the 6-destination Main Hub keys (completed in the Phase 8 full-suite verification pass).
