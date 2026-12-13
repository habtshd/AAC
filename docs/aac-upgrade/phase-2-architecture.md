# Phase 2 — AAC Architecture Mapping

**Source of Truth:** `docs/aac-upgrade/phase-1-audit.md`  
**Goal:** Define the smallest practical architectural upgrade that transforms the existing 13-hub communicator into a unified 5-intention offline Amharic AAC system while preserving all working audio, asset, accessibility, and data-safety mechanisms.

---

## 1. Target Architecture Overview

The upgraded architecture keeps the existing 3-layer Flutter + Riverpod + SQLite structure (`lib/data/`, `lib/services/`, `lib/ui/`, `lib/providers.dart`) without introducing new architectural frameworks, routers, or duplicate services.

### What Is Reused As-Is
- **Speech & Audio Pipeline:** `CommunicatorSpeechService`, `AudioService`, `MethodChannelTtsService` (`TtsService`), `kBundledSentenceAudio` (`bundled_sentences*.dart`), and `AssetRegistry`.
- **Media & Symbol Rendering:** `AacSymbol` (`lib/ui/symbol_widget.dart`), `media_store.dart`, `CommunicatorLayoutSpec`, `CommunicatorPalette`, `AccessibleAacColors` (`contrast.dart`), and `showEthiopicKeyboardModal`.
- **Data Safety & Storage Foundation:** `openAppDatabase()` with `backupDatabaseBeforeMigration()`, `Repository` abstraction (`SqliteRepository` + `InMemoryRepository`), `exportBackup()` / `importBackup()`, `edit_pin` lock, and `ProfilePreset`s.
- **Fixed Core Communication Bar:** `CommunicatorYesNoHelpBar` (`Yes / No / Help`) anchored in its existing motor-plan position.

### What Is Extended
- **Data & Models (`models.dart`, `database.dart`, `repository.dart`, `tile_repository.dart`):** Add `CommunicationIntention` enum (`greeting`, `response`, `request`, `question`, `preference`), first-class custom `Folder` records, and per-intention expression overrides while keeping `CommunicationTile` and existing `tileKey` formats (`<cat>.<slug>`, `extra:<slug>`, `custom:<id>`) intact.
- **Grammar & Message Engine (`sentence_builder.dart`, `communicator_screen.dart` / `providers.dart`):** Extend `SentenceBuilder` to resolve contextual expressions from `(CommunicationTile, CommunicationIntention, language)`; upgrade `CommunicatorSentenceNotifier` to maintain a composable token list with **Backspace** (delete last token), **Clear**, and **Speak/Stop**.
- **Main Shell & Navigation (`communicator_screen.dart`, `communicator_widgets.dart`):** Replace the 13-hub `home_grid` with the 5-intention Main Hub + Favorites, Folders, and Search access; extract modular views from the monolithic `communicator_screen.dart`.
- **Caregiver Form (`custom_word_screen.dart`):** Allow assigning an item to one or more categories/folders and previewing/overriding expressions per intention, while reusing bundled symbols/audio or custom media.

### Genuinely New Components Required (Minimal Set)
1. **Dedicated Offline Search View (`lib/ui/communicator_search_view.dart`):** Full-grid filterable offline search (by intention/category/folder) that lets users insert or speak matches without crowding the sentence bar.
2. **Caregiver Dashboard (`lib/ui/caregiver_dashboard_screen.dart`):** PIN-gated hub grouping Category/Folder Management, Communication Item Management, Backup/Restore, and Settings.
3. **Category & Folder Management View (`lib/ui/folder_management_screen.dart`):** CRUD for custom folders and visibility/ordering of intention categories.

### Separation of Child Mode vs. Caregiver Mode
| Concern | Child Mode (`editMode == false`) | Caregiver Mode (PIN-gated via `edit_pin`) |
|---|---|---|
| **Primary UI** | `CommunicatorScreen` (Sentence Bar + Main Hub / Category / Item Grid + Fixed `Yes / No / Help` bar) | `CaregiverDashboardScreen`, `FolderManagementScreen`, `CustomWordFormScreen`, `CommunicatorSettingsScreen`, and inline Edit Mode overlay |
| **Capabilities** | Tap intentions, categories, folders, favorites, search, compose/speak/backspace/clear messages | Create/edit/delete custom folders & items, assign items across intentions/folders, override built-in labels/images/audio, hide/reorder tiles, manage PIN & backups |
| **Safety** | No destructive controls visible; large touch targets (`≥72dp` phone / `≥88dp` tablet); fixed core bar | Requires `edit_pin` (when configured) to enter Settings, Caregiver Dashboard, or toggle `editMode` |

---

## 2. Communication Categories by Intention

| Intention | Behavior | Categories Shown (Reusing Existing Seeded & Custom Items) |
|---|---|---|
| **1. Greeting** (`greeting`) | Direct expression grid (1 tap) | Existing greeting expressions (`greetings.*` + greeting `sent_*` phrases) |
| **2. Response** (`response`) | Direct expression grid (1 tap) | Existing response expressions (`home.yes/no/stop/more/again/...`, `extra:maybe/i_dont_know/resp_*`, `greetings.thank_you`) |
| **3. Request** (`request`) | Select Category → Select Item | **Feeling**, **Food**, **People**, **Animals**, **Objects**, **Places**, **Body Parts** |
| **4. Question** (`question`) | Select Category → Select Item | **Feeling**, **Food**, **People**, **Animals**, **Objects**, **Places** |
| **5. Preference** (`preference`) | Select Category → Select Item | **People**, **Animals**, **Objects**, **Places**, **Feelings** |

*Note:* Custom caregiver folders can also be surfaced from the **Folders** entry on the Main Hub (and optionally linked to an intention), keeping the 5 core intentions clean and predictable.

---

## 3. Communication Workflow Diagram

```mermaid
flowchart TD
    Hub["Main Hub (CommunicatorScreen)"] --> Greet["Greeting (Direct Grid)"]
    Hub --> Resp["Response (Direct Grid)"]
    Hub --> Req["Request (7 Categories)"]
    Hub --> Quest["Question (6 Categories)"]
    Hub --> Pref["Preference (5 Categories)"]
    Hub --> Fav["Favorites (favorites + recent_tiles)"]
    Hub --> Fold["Folders (Custom & Saved Folders)"]
    Hub --> Srch["Offline Search (TileRepository)"]

    Req --> Cat["Select Category (communicatorNavProvider)"]
    Quest --> Cat
    Pref --> Cat
    Fold --> Item["Select CommunicationTile"]
    Srch --> Item
    Fav --> Item
    Greet --> Item
    Resp --> Item
    Cat --> Item

    Item --> Resolve["Resolve Contextual Expression (SentenceBuilder + TileOverride)"]
    Resolve --> Builder["Message Builder (CommunicatorSentenceNotifier: Append / Backspace / Clear)"]
    Builder --> Msg["Amharic / Active-Language Message (BuiltSentence)"]
    Msg --> Speech["CommunicatorSpeechService -> AudioService -> Bundled MP3 / Custom Audio / Android TTS"]
    Fixed["Fixed Core Bar (Yes / No / Help)"] --> Speech
```

---

## 4. Reusable Content Design

One canonical communication item (`items` row / `CommunicationTile`) is stored once and reused across multiple intentions and folders without duplicating image or audio files.

### Canonical Identity & Shared Media
- **Single Record:** e.g. `objects.phone` (`Item.slug = 'objects.phone'`, `tileKey = 'objects.phone'`).
- **Shared Assets:** `imagePath = 'symbols/phone.png'` and `audioByLang = {am: 'audio/am/phone.mp3', en: 'audio/en/phone.mp3', ...}` remain shared and resolved via `AssetRegistry` and `AacSymbol`.
- **Category & Folder Membership:** `objects.phone` belongs to the canonical category `objects` (and optionally to any caregiver-created folders). Because `Request`, `Question`, and `Preference` all include the `Objects` category, `objects.phone` automatically appears in all three intentions without duplicating the row.

### Contextual Expression Resolution
When a tile is tapped inside an active `CommunicationIntention`, `SentenceBuilder.buildForIntention(tile, intention: activeIntention, language: lang)` resolves the spoken and displayed expression in strict priority order:

1. **Per-Intention Caregiver/Seed Override** (e.g. `intentionOverrides[intention][lang]` stored in `TileOverride` or custom item metadata).
2. **Legacy Single `sentenceOverrideFor(lang)`** (when the intention matches the tile's default `templateType`, preserving backward compatibility).
3. **Intention Grammar Template** applied to `tile.displayLabel(lang)` (using existing Amharic morphology maps in `SentenceBuilder`, e.g., `_amharicBodyPainStems`, `_amharicPeopleAccusative`):

| Intention Context | Example Tile (`objects.phone` / `ስልክ`) | Resolved Amharic Expression | Bundled Audio Lookup (`kBundledSentenceAudio`) |
|---|---|---|---|
| **Request** (`request`) | `objects.phone` | `ስልክ እፈልጋለሁ` ("I want the phone") | Matches `audio/am/sent_*.mp3` if present → else TTS |
| **Question** (`question`) | `objects.phone` | `ስልክ የት ነው` ("Where is the phone?") | Matches `audio/am/sent_*.mp3` if present → else TTS |
| **Preference** (`preference`) | `objects.phone` | `ስልክ እወዳለሁ` ("I like the phone") | Matches `audio/am/sent_*.mp3` if present → else TTS |
| **Greeting / Response** | `greetings.hello` / `home.yes` | Spoken as-is (`ሰላም` / `አዎ`) | Human word/response clip → `sent_*.mp3` → TTS |

- **Favorites & Recent Integration:** Because `favorites` and `recent_tiles` key by canonical `tile_key` (and optionally store the last `intention` context), starring `objects.phone` works identically everywhere and never creates duplicate entries.

---

## 5. Screen Hierarchy & Navigation Diagram

```mermaid
flowchart TD
    Root["AacApp (lib/app.dart)"] --> Reg["RegistrationScreen"]
    Root --> Onb["OnboardingScreen"]
    Root --> Shell["CommunicatorScreen (Child Mode Shell)"]

    subgraph ChildStack["Child Mode Internal Stack (communicatorNavProvider)"]
        MainHub["Main Hub"]
        MainHub --> Greeting["Greeting Grid"]
        MainHub --> Response["Response Grid"]
        MainHub --> Request["Request Categories (7)"]
        MainHub --> Question["Question Categories (6)"]
        MainHub --> Preference["Preference Categories (5)"]
        MainHub --> Favorites["Favorites & Recent"]
        MainHub --> Folders["Folders List"]
        MainHub --> Search["Offline Search View"]

        Request --> ReqItems["Request Item Grid"]
        Question --> QItems["Question Item Grid"]
        Preference --> PrefItems["Preference Item Grid"]
        Folders --> FolderItems["Folder Item Grid"]
    end

    Shell --> ChildStack
    Shell -->|"PIN Check (edit_pin)"| Settings["CommunicatorSettingsScreen"]
    Shell -->|"PIN Check (edit_pin)"| CaregiverDash["CaregiverDashboardScreen"]
    Settings --> CaregiverDash
    Settings --> Pro["ProSubscriptionPage"]

    subgraph CaregiverRoutes["Caregiver Mode Routes (Navigator.push)"]
        CaregiverDash --> CatMgmt["Category & Folder Management (FolderManagementScreen)"]
        CaregiverDash --> ItemMgmt["Communication Item Management (Item List + CustomWordFormScreen)"]
        CaregiverDash --> EditToggle["Toggle Inline Edit Mode on Child Grid"]
    end
```

- **Child Mode Navigation:** Remains inside `communicatorNavProvider` (`List<CommunicatorRoute>`) with `PopScope` back handling, keeping the top `CommunicatorSentenceBar` and fixed `CommunicatorYesNoHelpBar` persistently visible on every Child Mode screen.
- **Caregiver Mode Navigation:** Uses standard `Navigator.push` routes gated by `edit_pin`, isolating caregiver management forms from Child Mode accidental taps.

---

## 6. Existing-to-Target Component Mapping

| Existing Component | Current Role | Target Role | Action |
|---|---|---|---|
| `lib/main.dart` & `lib/app.dart` (`AacApp`) | App bootstrap, SQLite/InMemory init, theme, top-level route gate | Unchanged bootstrap and routing into `CommunicatorScreen` | **Reuse** |
| `lib/data/database.dart` (`openAppDatabase`, `backupDatabaseBeforeMigration`) | Schema v10, incremental migrations, seed sync, `.bak` backup | Additive v11 schema (folders, folder-item links, intention overrides) with `.bak` preservation | **Modify** |
| `lib/data/models.dart` (`Item`, `AppSettings`, `TileOverride`, `CustomWordInput`, `ProfilePreset`) | Domain models, settings, per-tile override JSON | Add `CommunicationIntention`, `CommunicationFolder`, and optional per-intention override map on `TileOverride` & `CustomWordInput` | **Modify** |
| `lib/data/repository.dart` (`Repository`, `SqliteRepository`, `InMemoryRepository`) | CRUD for items, settings, favorites, recents, prefs, JSON backup/import | Add folder CRUD, folder-item assignment, and backup/import v2 parity across SQLite & InMemory | **Modify** |
| `lib/data/tile_repository.dart` (`TileRepository`, `CommunicationTile`, `CommunicatorCategoryTile`) | Merges seed JSON, SQLite items, overrides, prefs into 13 hubs & category grids | Expose 5-intention category lists, category-filtered reusable tiles, folder queries, and unified offline search | **Modify** |
| `lib/services/sentence_builder.dart` (`SentenceBuilder`, `BuiltSentence`) | Builds single-tile sentences for 7 legacy templates (`request`, `need`, `action`, `feeling`, `pain`, `place`, `response`) | Add intention-aware `buildForIntention()` supporting all 5 intentions (`greeting`, `response`, `request`, `question`, `preference`) while matching `kBundledSentenceAudio` | **Modify** |
| `lib/services/communicator_speech_service.dart`, `audio_service.dart`, `tts_service.dart` | Priority audio playback (custom → word/response → `sent_*` → Android TTS), interrupt safety, emergency chime | Unchanged speech engine; add multi-token sequential speak helper only if needed for composed messages | **Reuse** |
| `lib/services/asset_registry.dart` & `media_store.dart` | Manifest-cached asset validation, alias resolution, custom media storage | Unchanged; reused by Caregiver asset picker to reuse existing bundled symbols/audio | **Reuse** |
| `lib/providers.dart` | Core repositories, settings, speech, legacy `messageProvider` & `PredictionService` | Centralize communicator providers (`communicatorNavProvider`, `communicatorSentenceProvider`, intention/folder/search providers, `tileDataVersionProvider`) and retire redundant invalidations | **Modify** |
| `lib/ui/communicator_screen.dart` (`CommunicatorScreen`, `CommunicatorNavNotifier`, `CommunicatorSentenceNotifier`) | Monolithic 2,313-line shell with 13-hub home grid and single-string sentence replacement | Streamlined 3-zone shell hosting the 5-intention Main Hub, reusable category/folder grids, Search, Favorites, and composable sentence bar | **Modify** |
| `lib/ui/communicator_widgets.dart` (`CommunicatorSentenceBar`, `CommunicatorYesNoHelpBar`, tile cards) | Sentence bar (Clear/Speak/Stop/Settings/Search overlay), fixed Yes/No/Help bar, tile cards | Add token-level **Backspace** button and optional token chips to `CommunicatorSentenceBar`; preserve `CommunicatorYesNoHelpBar` | **Modify** |
| `lib/ui/communicator_responsive.dart`, `symbol_widget.dart`, `contrast.dart`, `amharic_keyboard_dialog.dart` | Responsive metrics, WCAG contrast, symbol loading, Ethiopic keyboard | Unchanged responsive/accessibility foundation | **Reuse** |
| `lib/ui/communicator_settings_screen.dart` | Language, display/touch accessibility, edit mode, PIN, backup, PRO | Add entry link to `CaregiverDashboardScreen`; keep existing accessibility & backup controls | **Modify** |
| `lib/ui/custom_word_screen.dart` (`CustomWordFormScreen`) | Add/edit custom words & override built-in tiles/folders | Extend to pick multiple categories/folders, select existing bundled symbols/audio, and preview/edit per-intention expressions | **Modify** |
| `lib/ui/sentences_page.dart` (`PhrasesCategoryView`) | Bundled & custom phrase grid with topic chips | Retain for saved/bundled phrases inside Folders or Greeting/Response quick phrases | **Reuse** |
| `lib/ui/communicator_search_view.dart` | *(Does not exist)* | Dedicated offline search grid with intention/category/folder filters and tap-to-speak/append | **Create** |
| `lib/ui/caregiver_dashboard_screen.dart` | *(Does not exist)* | PIN-gated Caregiver Dashboard linking Category/Folder Management, Item Management, Edit Mode, and Backup | **Create** |
| `lib/ui/folder_management_screen.dart` | *(Does not exist)* | CRUD UI for custom folders and category visibility/order | **Create** |

---

## 7. Data and State-Flow Design

### End-to-End Data Flow
1. **Storage → Repository → UI:** `SqliteRepository` (or `InMemoryRepository`) → `TileRepository` (merges seed JSON + SQLite `items` + `folders` + `favorites` + `communicator_tile_prefs` + `TileOverride`) → Riverpod `FutureProvider`s → `CommunicatorScreen` / Caregiver screens.
2. **Intention-Aware Expression Retrieval:**
   - Each `CommunicatorRoute` carries `CommunicationIntention? intention` (e.g., `request`, `question`, `preference`, `greeting`, `response`).
   - When the user taps a `CommunicationTile`, the UI passes `(tile, route.intention, settings.resolvedLanguage)` to `SentenceBuilder.buildForIntention(...)`.
   - `SentenceBuilder` returns a `BuiltSentence` with resolved text and `bundledSentRelativePath` (pointing to `assets/audio/<lang>/sent_<hash>.mp3` when matched).
3. **Message State (`CommunicatorSentenceNotifier`):**
   - Holds `List<MessageToken>` (each token stores `tile`, `intention`, `builtSentence`) plus derived `displayText`.
   - **Tap Tile:** In single-utterance mode (Greeting/Response/templated sentence) or compose mode, updates/appends to the message state and triggers `CommunicatorSpeechService`.
   - **Backspace:** Removes the last token (`removeLast()`); **Clear:** stops speech and clears all tokens; **Speak / Stop:** speaks the current message or stops active playback.
   - Replaces the split between legacy `messageProvider` and `communicatorSentenceProvider` so there is one source of truth.
4. **Favorites & Folders Integration:**
   - Favorites (`communicatorFavoritesProvider`) resolve canonical `tileKey`s from the `favorites` table; tapping a favorite uses its stored/default intention (or active intention if filtered).
   - Folders (`communicatorFoldersProvider`) resolve custom folders + linked `tileKey`s, reusing the same tile grid widget as category screens.
5. **Caregiver Edits Refreshing Child Mode:**
   - Introduce a single `tileDataVersionProvider = StateProvider<int>((ref) => 0)` watched by read-only `TileRepository` `FutureProvider`s.
   - Any Caregiver CRUD mutation (add/edit/delete item or folder, toggle favorite, hide/reorder, reset override, import backup) simply increments `tileDataVersionProvider`, automatically refreshing all Child Mode grids, Search, Favorites, and Folders without maintaining a 14-line manual `ref.invalidate` list.

### Riverpod Provider Reuse Plan
- **Reuse Directly:** `repositoryProvider`, `tileRepositoryProvider`, `assetRegistryProvider`, `ttsServiceProvider`, `audioServiceProvider`, `communicatorSpeechServiceProvider`, `settingsProvider`, `activeProfilePresetProvider`, `editModeProvider`, `editPinProvider`, `isSpeakingProvider`, `trialStateProvider`, `dedicatedModeProvider`, `subscriptionProvider`.
- **Extend / Consolidate:** `communicatorNavProvider`, `communicatorSentenceProvider`, `communicatorFavoritesProvider`, `communicatorRecentTilesProvider`, `communicatorFixedBarTilesProvider`, `communicatorSearchTilesProvider`.
- **New Focused Providers:** `tileDataVersionProvider`, `intentionCategoriesProvider(CommunicationIntention)`, `intentionCategoryTilesProvider((intention, categorySlug))`, `communicatorFoldersProvider`, `folderTilesProvider(folderId)`.

---

## 8. Implementation Roadmap

| Order | Phase / Milestone | Key Scope | Dependencies & Major Risks |
|---|---|---|---|
| **1** | **Database & Models (Phase 3)** | Additive SQLite v11 schema (folders, folder-item links, intention overrides), `models.dart`, `SqliteRepository` + `InMemoryRepository` + `exportBackup()`/`importBackup()`. | **Risk:** Data loss or breaking existing `tile_key`s. **Mitigation:** Keep all v10 tables/slugs unchanged; test v10 → v11 upgrade with pre-migration `.bak` and custom items/favorites. |
| **2** | **Communication Engine (Phase 4)** | `SentenceBuilder.buildForIntention()` for all 5 intentions; composable `CommunicatorSentenceNotifier` (append, backspace, clear); speech playback verification. | **Dependency:** Phase 3 models. **Risk:** Falling back from bundled `sent_*.mp3` to TTS if Amharic phrasing drifts. **Mitigation:** Unit-test exact `kBundledSentenceAudio` hit rates across all 5 intentions. |
| **3** | **Main Hub & Navigation (Phase 5)** | Centralize Riverpod providers + `tileDataVersionProvider`; refactor `CommunicatorScreen` to 5-intention Main Hub, exact category lists (7/6/5), `CommunicatorSentenceBar` with Backspace, and `CommunicatorSearchView`. | **Dependency:** Phases 3–4. **Risk:** Regressing `CommunicatorScreen` (2,313 lines) or shifting fixed `Yes/No/Help`. **Mitigation:** Extract focused child widgets; keep `CommunicatorYesNoHelpBar` and `CommunicatorLayoutSpec` untouched. |
| **4** | **Caregiver Management (Phase 6)** | Build `CaregiverDashboardScreen` and `FolderManagementScreen`; extend `CustomWordFormScreen` for multi-category/folder assignment, bundled asset reuse, and per-intention expression overrides. | **Dependency:** Phases 3–5. **Risk:** Accidental child access or orphaned custom media. **Mitigation:** Gate all entry points with `edit_pin`; preserve reference-counted media cleanup in `TileRepository`. |
| **5** | **Favorites & Organization (Phase 7)** | Wire Favorites & Recent into Main Hub, allow starring/assigning items to custom folders, polish reordering inside folders and categories. | **Dependency:** Phases 5–6. **Risk:** Inconsistent ordering between Child Mode and Edit Mode. **Mitigation:** Single ordering helper in `TileRepository`. |
| **6** | **Accessibility & Testing (Phase 8)** | Verify min touch targets (72dp/88dp), high-contrast, `textSize` 0–2 + 1.5x text scale, `touchDelayMs`, `AssetRegistry.auditVocabulary()`, offline speech across `am/en/om/ti`, and full regression tests. | **Dependency:** Phases 3–7. **Risk:** Layout overflow on small phones or landscape. **Mitigation:** Widget tests across phone portrait, phone landscape, and tablet viewports. |

---

## 9. Important Architectural Decisions

1. **Extend `TileRepository` & `CommunicatorRoute` Instead of Rewriting Navigation/Data:** Avoids churn across 306 seeded items, 18 extra tiles, and existing widget tests; preserves `PopScope` and persistent 3-zone shell.
2. **Canonical Item + Contextual Intention Resolution:** One `CommunicationTile` serves Request, Question, Preference, Folders, and Favorites—eliminating duplicate assets and keeping `favorites`/`recent_tiles`/`TileOverride` keys stable.
3. **Preserve `kBundledSentenceAudio` Amharic Keys:** New `request`, `question`, and `preference` templates will align with existing bundled Amharic sentence phrasing first so human recordings (`assets/audio/{am,en,om,ti}/sent_*.mp3`) remain primary and TTS stays a fallback.
4. **Centralized Versioned Invalidation (`tileDataVersionProvider`):** Replaces 14 manual `ref.invalidate` calls in `CommunicatorScreen` so Caregiver CRUD automatically refreshes Child Mode reliably.
5. **Strict Offline & Motor-Plan Preservation:** Zero new packages, zero asset moves/renames, fixed `Yes / No / Help` bar positions, and additive-only DB migration protected by `backupDatabaseBeforeMigration()`.
