# Phase 1 — Technical Audit: Existing Offline Ethiopian AAC Application

**Scope:** Read-only architectural audit of the existing Flutter/Dart/Riverpod/SQLite offline AAC application to inform Phase 2 design without re-inspecting the codebase.

---

## A. Project Architecture

- **Framework & Stack:** Flutter + Dart (`sdk: >=3.3.0 <4.0.0`), `flutter_riverpod` (^2.6.1), `sqflite` (^2.3.3), `audioplayers` (^6.1.0), `image_picker`, `record`, `path_provider`, `permission_handler`, `crypto`, plus update/sync packages (`dio`, `connectivity_plus`, `open_filex`, `package_info_plus`).
- **Entry Point (`lib/main.dart` & `lib/app.dart`):**
  - `main()` initializes storage: on mobile (Android/iOS) opens SQLite via `openAppDatabase()` and wraps it in `Repository(db)` (`SqliteRepository`); on Web/Desktop (or as mobile SQLite failure fallback) loads `InMemoryRepository.loadFromSeed()`. If both fail, renders `DatabaseErrorApp`.
  - Preloads `AppSettings`, `edit_pin`, `TrialState` (`TrialService`), `DedicatedModeState` (`DedicatedModeService`), and `SubscriptionState` (`SubscriptionService`), enforcing free-tier language fallback (`om`/`ti` → `am` if not PRO).
  - Launches `AacApp` inside `ProviderScope` with initial provider overrides.
  - `AacApp` configures `MaterialApp` (`Menbere` font, light/high-contrast `ThemeData`, clamped `textScaler` max `1.5x`) and routes to `RegistrationScreen` → `OnboardingScreen` → `CommunicatorScreen`.
- **Layering (`lib/`):**
  - `lib/data/`: `database.dart` (schema v10, migrations, seeding, pre-migration backup), `models.dart` (domain models & `AppSettings` & `TileOverride`), `repository.dart` (`Repository`, `SqliteRepository`, `InMemoryRepository`), `tile_repository.dart` (`TileRepository`, `CommunicationTile`, `CommunicatorCategoryTile`).
  - `lib/services/`: Speech (`CommunicatorSpeechService`, `AudioService`, `MethodChannelTtsService`/`TtsService`), grammar & phrases (`SentenceBuilder`, `bundled_sentences.dart`, `bundled_sentences_en.dart`, `bundled_sentences_i18n.dart`, `oromo_grammar_audio.dart`, `tigrigna_grammar_audio.dart`), assets/media (`AssetRegistry`, `media_store.dart`, `web_media_picker*.dart`), prediction (`PredictionService`), device/auth/lifecycle (`DedicatedModeService`, `DeviceControlService`, `DeviceInfoService`, `AuthSecurity`, `TrialService`, `SubscriptionService`, `SyncService`, `UpdateService`).
  - `lib/ui/`: `CommunicatorScreen`, `CommunicatorSettingsScreen`, `CustomWordFormScreen`, `PhrasesCategoryView`, `OnboardingScreen`, `RegistrationScreen`, `ProSubscriptionPage`, `amharic_keyboard_dialog.dart`, `update_dialog.dart`, plus shared UI modules (`communicator_widgets.dart`, `communicator_responsive.dart`, `symbol_widget.dart`, `contrast.dart`).
  - `lib/providers.dart`: Central Riverpod provider definitions (with additional communicator-specific providers defined in `lib/ui/communicator_screen.dart` and `lib/ui/sentences_page.dart`).

---

## B. Existing Screens and Navigation

| Screen / View | File | Role & Entry |
|---|---|---|
| `RegistrationScreen` | `lib/ui/registration_screen.dart` | Offline-first Sign-Up/Sign-In gate (`!trialState.isRegistered \|\| !trialState.isSignedIn`). |
| `OnboardingScreen` | `lib/ui/onboarding_screen.dart` | First-run profile preset (`general`, `child`, `adult`, `older_adult`) and accessibility setup (`!settings.hasCompletedOnboarding`). |
| `CommunicatorScreen` | `lib/ui/communicator_screen.dart` | Main 3-zone AAC shell (Top `CommunicatorSentenceBar`, Middle grid zone, Fixed `CommunicatorYesNoHelpBar`). |
| `PhrasesCategoryView` | `lib/ui/sentences_page.dart` | Embedded middle-zone view for `CommunicatorPageKind.phrases` with horizontal topic `ChoiceChip` filter. |
| `CommunicatorSettingsScreen` | `lib/ui/communicator_settings_screen.dart` | Pushed via `Navigator.push` (PIN-gated if `edit_pin` set). Language, voice status, grid columns (3–6), text size, touch hold delay, high contrast, edit mode, PIN, backup/import, PRO. |
| `CustomWordFormScreen` | `lib/ui/custom_word_screen.dart` | Pushed via `Navigator.push` from Edit Mode or Settings to add custom words or edit built-in tiles/category folders (4-language labels, image, per-language audio recording/import, category, grammar template, article/plural, sentence override). |
| `ProSubscriptionPage` | `lib/ui/pro_subscription_page.dart` | Pushed from Settings for PRO trial/subscription/restore (`om`/`ti` unlock). |
| Ethiopic Keyboard Modal | `lib/ui/amharic_keyboard_dialog.dart` | `showEthiopicKeyboardModal()` bottom sheet for Amharic/Tigrigna Ge'ez Fidel typing when `showAmharicKeyboard` is enabled. |
| `UpdateDialog` | `lib/ui/update_dialog.dart` | App update modal triggered via `UpdateService`. |

- **Internal Communicator Navigation:** Managed by `communicatorNavProvider` (`CommunicatorNavNotifier`, a `List<CommunicatorRoute>` stack) intercepted by `PopScope`.
  - `CommunicatorPageKind` values: `home`, `hubSubCategories`, `words`, `sentenceHub`, `requests`, `category`, `phrases`, `favorites`.
  - Home grid currently displays 13 top-level hubs (`home_grid` in seed JSON): 9 sentence hubs (`sent_requests`, `sent_action_place_requests`, `sent_questions`, `sent_pain_help`, `sent_feelings`, `sent_likes`, `sent_observations`, `sent_past_actions`, `sent_greetings_responses`), plus `words`, `actions`, `phrases`, `favorites`.
  - Hubs listed in `TileRepository.hubWithSubCategoriesSlugs` route through `hubSubCategories` (`food_drink`, `object`, `animal`, `people`, `body`, `all`) before displaying tiles. `words` opens `words_grid` (7 folders), and `requests` opens `requests_grid` (9 subtiles, some one-tap).

---

## C. Current Communication Workflow

1. **Category & Tile Display:** `TileRepository` merges `assets/seed/vocabulary.json` metadata (`communicator_categories`, `communicator_tiles`), SQLite `items` (seeded + custom), `favorites`, `recent_tiles`, `communicator_tile_prefs` (hide/reorder), and `TileOverride` JSON from `settings`. `AacSymbol` (`lib/ui/symbol_widget.dart`) loads symbols from `data:` URI, web `blob:`, absolute device file path, `assets/symbols/<slug>.png` (with alias mapping), or falls back to `_SymbolPainter`/Material icon.
2. **Selecting a Tile:** Tapping a tile in normal mode calls `handleSpeakTile(tile)`:
   - Runs `SentenceBuilder.build(tile, language: lang)` to apply a single-tile grammar template (`request`, `need`, `action`, `feeling`, `pain`, `place`, `response`) or `sentence_override`.
   - **Replaces** `communicatorSentenceProvider` (`CommunicatorSentenceState`) with that single `BuiltSentence` text, `activeTile`, and `selectedKey`.
   - Immediately speaks via `CommunicatorSpeechService.speakTile()` and records usage via `TileRepository.recordRecent()`.
3. **Message Building:**
   - **Single-utterance replacement model** in `CommunicatorScreen`: tapping a tile immediately produces and speaks a full single-tile templated sentence (or bundled sentence) rather than appending multiple word tiles into a multi-token sentence bar.
   - Users can also type directly into `CommunicatorSentenceBar` (which shows live search suggestions from `communicatorSearchTilesProvider`) or use `showEthiopicKeyboardModal()` and tap **Speak** to utter custom text.
   - Legacy multi-item `MessageNotifier` (`messageProvider`) still exists in `lib/providers.dart` and feeds `PredictionService`, but `CommunicatorScreen` does not append tapped tiles to `messageProvider`.
4. **Speaking Messages (`CommunicatorSpeechService` → `AudioService` → `MethodChannelTtsService`):**
   - Custom words: active-language custom audio file → TTS fallback.
   - `response` tiles: human word/response clip → bundled `sent_<hash>` clip → TTS fallback.
   - Template tiles: bundled `sent_<hash>` clip (looked up via Amharic sentence key in `kBundledSentenceAudio`, remapped to `audio/<lang>/`) → single-word clip fallback (for help/pain/exact matches) → offline Android `TextToSpeech` via `MethodChannel('et.aac/tts')`.
   - `AudioService` uses generational cancellation (`_currentGen`) to interrupt cleanly on rapid taps, never falls back to device TTS for `om`/`ti` (triggers visual feedback instead), and supports two-tone PCM WAV emergency chime (`generateAlertChime()`).
5. **Deleting & Clearing Selections:**
   - `CommunicatorSentenceBar` has **Clear** (`handleClearSentenceBar`: calls `speech.stop()` and `communicatorSentenceProvider.clear()`) and **Stop** (while speaking).
   - There is **no token-level Backspace / Delete-last-item button** in `CommunicatorSentenceBar` (only full Clear, or keyboard backspace while typing text).
6. **Storing Preferences:**
   - Persisted in SQLite `settings` key-value table via `SettingsNotifier` (`grid_columns`, `layout_mode`, `edit_mode`, `touch_delay_ms`, `clip_gap_ms`, `high_contrast`, `text_size`, `active_profile`, `onboarding_completed`, `play_emergency_alert_tone`, `orientation_preference`, `keep_screen_awake`, `animate_symbols`, `app_language`, `show_prediction_strip`, `show_amharic_keyboard`, `edit_pin`, `communicator_tile_overrides_v1`, plus trial/auth/subscription/dedicated-mode keys).

---

## D. Riverpod State Management

### Core Providers (`lib/providers.dart`)
- **Repositories & Services:** `repositoryProvider`, `tileRepositoryProvider`, `assetRegistryProvider`, `ttsServiceProvider`, `audioServiceProvider`, `communicatorSpeechServiceProvider`, `trialServiceProvider`, `deviceInfoServiceProvider`, `syncServiceProvider`, `updateServiceProvider`, `dedicatedModeServiceProvider`, `subscriptionServiceProvider`.
- **Settings & Profiles:** `initialSettingsProvider`, `settingsProvider` (`SettingsNotifier` → `AppSettings`), `activeProfilePresetProvider`, `editModeProvider`, `editPinProvider`.
- **Speech & Status:** `isSpeakingProvider` (`SpeakingNotifier` → `bool`), `speakingProvider` (alias).
- **Legacy Board / Prediction Providers:** `categoriesProvider`, `subcategoriesProvider`, `selectedCategoryProvider`, `selectedSubcategoryProvider`, `itemsProvider`, `quickAccessItemsProvider`, `allItemsProvider`, `savedSentencesProvider`, `messageProvider` (`MessageNotifier` → `List<Item>`), `learnedTransitionsProvider`, `predictedItemsProvider`, `predictedSentencesProvider`.
- **Lifecycle/Access Providers:** `initialTrialStateProvider`, `trialStateProvider`, `initialDedicatedModeProvider`, `dedicatedModeProvider`, `initialSubscriptionProvider`, `subscriptionProvider`, `deviceInfoProvider`, `installedVersionNameProvider`.

### Communicator UI Providers (`lib/ui/communicator_screen.dart` & `lib/ui/sentences_page.dart`)
- **Navigation & Utterance:** `communicatorNavProvider` (`List<CommunicatorRoute>`), `communicatorSentenceProvider` (`CommunicatorSentenceState`), `favoritesTabProvider` (`'starred'` / `'recent'`).
- **Tile & Category Data:** `communicatorHomeCategoriesProvider`, `communicatorWordsCategoriesProvider`, `communicatorRequestsSubtilesProvider`, `communicatorFixedBarTilesProvider`, `communicatorCategoryTilesProvider`, `communicatorCategoryTilesEditProvider`, `communicatorFavoritesProvider`, `communicatorRecentTilesProvider`, `communicatorSearchTilesProvider`, `communicatorHubSentenceTilesProvider`, `communicatorWordSubCategoryTilesProvider`, `communicatorFavoriteSubCategoryTilesProvider`, `communicatorBundledPhrasesProvider`.
- **Cache Invalidation Pattern:** Mutations call local `invalidateTileProviders()` inside `CommunicatorScreen.build()` to invalidate 14 providers manually.

---

## E. SQLite Tables, Relationships & Data Safety

- **Location:** `<getDatabasesPath()>/aac.db` (non-web mobile); Web/Desktop use `InMemoryRepository.loadFromSeed()` (non-persistent).
- **Schema Version:** `kCurrentDatabaseVersion = 10` (`lib/data/database.dart`), with incremental `onUpgrade` paths from v1 through v10. Foreign keys enabled via `PRAGMA foreign_keys = ON`.
- **Seed Versioning:** Controlled separately via `settings['seed_version']` against `assets/seed/vocabulary.json` (`version: 22`). On seed bump, `_seedIfNeeded()` upserts seeded categories/subcategories/items and deletes obsolete `is_custom = 0` items while preserving `is_custom = 1` custom items.
- **Backup Strategy:**
  1. **Automatic Pre-Migration File Backup:** `backupDatabaseBeforeMigration()` reads SQLite header bytes 60..63 (`user_version`) before opening and copies `aac.db` (plus `-wal`/`-shm`) to `aac.db.v<version>.bak` if `user_version < targetVersion`.
  2. **Manual JSON Export/Import:** `Repository.exportBackup()` / `importBackup()` exports `custom_items`, Base64-encoded `custom_media_files` (from `<appDocs>/custom_media/`), `user_layouts`, `saved_sentences`, `settings` (including `communicator_tile_overrides_v1`), `favorites`, `recent_tiles`, and `communicator_tile_prefs`.

### Tables & Relationships

| Table | Primary Key | Foreign Keys / Relationships | Purpose |
|---|---|---|---|
| `categories` | `id` (AUTOINCREMENT), `slug` (UNIQUE) | Referenced by `subcategories`, `items` | Legacy 10 categories (`name_am/en/om/ti`, `color`, `icon`, `sort_order`). |
| `subcategories` | `id` (AUTOINCREMENT) | `category_id → categories(id) ON DELETE CASCADE` | Legacy subcategories per category. |
| `items` | `id` (AUTOINCREMENT), `slug` (UNIQUE) | `category_id → categories(id) ON DELETE CASCADE`; `subcategory_id → subcategories(id) ON DELETE SET NULL` | Seeded (306) & custom (`is_custom = 1`) vocabulary items. Stores 4-lang labels, `symbol_path`/`image_path`, `audio_path` + `audio_en/am/om/ti`, `word_type`, `grammar_role`, `semantic_tags`, `accepts_tags`, `related_json`, `article_*`, `is_plural_*`, `sentence_override_*`, `communicator_category`, `also_in_categories` (JSON array), `template_type`, `is_hidden`, `position`, `sort_order`. |
| `user_layouts` | `tile_id` | Logical ref to `items(id)` (no FK constraint) | Legacy per-item grid positions. |
| `saved_sentences` | `id` (AUTOINCREMENT) | `tile_ids` JSON array (no FK constraint) | Legacy saved multi-tile sentences (`sentence_text`, `created_at`). |
| `settings` | `name` | None | Key-value app settings, PIN, `seed_version`, `communicator_tile_overrides_v1` JSON blob, auth/trial/sub state. |
| `word_transitions` | `(prev2, prev1, next_label)` | None | Trigram counts for `PredictionService`. |
| `favorites` | `tile_key` | Logical ref (`<slug>`, `extra:<slug>`, `custom:<id>`, `phrase_*`) | Starred tiles with `sort_order` and `created_at`. |
| `recent_tiles` | `tile_key` | Logical ref | Usage history (`spoken_text`, `use_count`, `used_at`, capped at 50 rows). |
| `communicator_tile_prefs` | `tile_key` | Logical ref | Per-tile `communicator_category`, `custom_position`, and `is_hidden` overrides. |

---

## F. Existing Images, Audio, and Text Organization

- **Vocabulary & Category Metadata (`assets/seed/vocabulary.json`, version 22):**
  - `categories`: 10 legacy categories totaling **306 items** (`home`: 44, `feelings`: 25, `food`: 37, `objects`: 38, `people`: 31, `greetings`: 25, `places`: 28, `actions`: 29, `body`: 22, `animals`: 27).
  - `communicator_categories`: `home_grid` (13 hubs), `words_grid` (7 folders), `requests_grid` (9 subtiles).
  - `communicator_tiles`: 18 standalone extra tiles (loaded as `extra:<slug>` in `TileRepository`).
  - `response_items`: Additional response metadata.
  - Note: Seeded tiles carry `communicator_category` and `also_in_categories`, enabling cross-category reuse without duplicating assets.
- **Bundled Sentence Maps (Generated Dart code):**
  - `lib/services/bundled_sentences.dart`: `kBundledSentenceAudio` (Amharic sentence → `audio/am/sent_<hash>.mp3`, ~820 entries).
  - `lib/services/bundled_sentences_en.dart` & `bundled_sentences_i18n.dart`: Parallel English, Oromo, and Tigrigna text mappings.
- **Symbols (`assets/symbols/`):** **327** image files (PNG), plus `assets/logo/app_logo_liquid_glass.png`. Validated and indexed at runtime by `AssetRegistry` using Flutter's `AssetManifest` with verified alias mapping (`resp_yes` → `yes`, `resp_no` → `no`, `pain_shortcut` → `pain`, `emergency` → `emergency_help`).
- **Audio (`assets/audio/{am,en,om,ti}/`):**
  - `am`: **1,598** files (`849` `sent_*`, `174` `conv_*`, `575` word/related clips).
  - `en`: **1,322** files (`821` `sent_*`, `501` word clips).
  - `om`: **1,038** files (`521` `sent_*`, `517` word clips).
  - `ti`: **1,322** files (`821` `sent_*`, `501` word clips).
- **Fonts (`assets/fonts/`):** `Menbere` (400, 600, 700) and `NotoSansEthiopic` alias pointing to `Menbere`.
- **User-Created Media:** Stored under `<getApplicationDocumentsDirectory()>/custom_media/` via `lib/services/media_store.dart` (images square-cropped & resized to ≤512px PNG; audio recorded via `record` or imported; Web uses inline `data:`/`blob:` URIs).

---

## G. Existing Working Functionality (Must Be Preserved)

1. **Offline Audio & TTS Pipeline:** `CommunicatorSpeechService` + `AudioService` + `MethodChannelTtsService` with priority resolution (custom recording → human clip → bundled `sent_<hash>` → offline Android TTS), generational interrupt safety, emergency alert chime, and `om`/`ti` non-TTS protection.
2. **Asset Integrity & Reuse (`AssetRegistry` + `AacSymbol`):** Manifest-cached resolution, alias mapping, device-file/inline-URI support, and graceful vector fallback without touching bundled assets.
3. **4-Language Support & Grammar Templates:** `SentenceBuilder` supporting `am`, `en`, `om`, `ti` with Amharic body-pain/kinship morphology, English articles/plurals, and per-language `sentence_override`.
4. **Fixed Core Communication Bar:** Persistent `Yes / No / Help` (`CommunicatorYesNoHelpBar`) anchored at bottom (portrait/tablet) or right rail (phone landscape).
5. **Caregiver Edit Mode & Non-Destructive Overrides:** PIN protection (`edit_pin`), add/edit/delete custom words (`CustomWordFormScreen`), edit/reset built-in tiles & folders via `TileOverride`, hide/unhide & reorder tiles via `communicator_tile_prefs`.
6. **Favorites & Recent History:** Star/unstar + reorder (`favorites` table) and usage frequency/recency tracking (`recent_tiles` table).
7. **Offline Search in Sentence Bar:** Live scored search overlay across `communicatorSearchTilesProvider` (all 4 languages + slugs) that navigates to the tile's folder and speaks it.
8. **Accessibility & Responsive Layout:** `CommunicatorLayoutSpec` (min 72dp phone / 88dp tablet touch targets, phone landscape rail, max content width 1200dp), high-contrast theme, `textSize` (0–2) + clamped `textScaler`, `touchDelayMs` hold-to-select, `ProfilePreset`s, Ethiopic Fidel keyboard modal, and JSON backup/restore + pre-migration `.bak` safety.

---

## H. Missing or Incomplete Functionality (vs. Proposed Upgrade)

1. **Five Communication Intentions Workflow:** The current home grid has **13 fragmented hubs** (9 sentence hubs + `words`, `actions`, `phrases`, `favorites`) rather than a unified 5-intention architecture (**1. Greeting, 2. Response, 3. Request, 4. Question, 5. Preference**).
   - **Greeting** is merged into `sent_greetings_responses` (and legacy `greetings` category) without a dedicated top-level intention flow.
   - **Question** only exists as a flat bundled-sentence hub (`sent_questions`), not an interactive intention builder (`Who/What/Where/When/Why` + reusable target items).
   - **Preference** ("I like / I don't like / favorite") is split across `sent_likes` and `feelings`/`responses`, with no dedicated `preference` template type in `SentenceBuilder` (current templates are only `request`, `need`, `action`, `feeling`, `pain`, `place`, `response`).
2. **Multi-Step / Reusable Message Composition:** `CommunicatorSentenceNotifier` only stores a single flat string (`text`) and replaces it on every tile tap. There is no multi-token message strip (e.g., Intention + Object/Person/Place), no **word/token-level Delete/Backspace**, and legacy `MessageNotifier` (`messageProvider`) is disconnected from `CommunicatorScreen`.
3. **Custom Folders CRUD:** Caregivers can edit/override existing seeded category folders (`home_cat:*`, `word_cat:*`, `req_sub:*`) and create/edit/delete custom words, but **cannot create, delete, or organize custom folders** (no `folders` table or folder CRUD in `Repository`/`TileRepository`; categories are hardcoded to `kCustomWordCategories` and `vocabulary.json`).
4. **Reusable Communication Items Across Intentions:** Although `items.also_in_categories` exists for seeded items, `CustomWordInput` only accepts a single `communicatorCategory` and single `templateType`—custom items cannot be reused dynamically across multiple intentions (e.g., "Water" used in Request, Question, and Preference).
5. **Offline Search Scope & Ergonomics:** Search currently lives inside the sentence input bar dropdown (capped at 12 results, mixed with sentence display/typing), rather than a dedicated filterable offline search view with folder/intention filtering and direct insert-into-message support.
6. **Saved / Custom Phrase & Sentence CRUD:** The `saved_sentences` table and `savedSentencesProvider` exist in `Repository`/`providers.dart` but are not wired into `CommunicatorScreen` or `PhrasesCategoryView` (custom phrases are stored as custom `items` in category `'phrases'`).
7. **Edit Mode Coverage & Reordering:** Reordering is one-step-at-a-time via bottom sheet ("Move earlier/later") rather than direct drag-and-drop, and `sentenceHub` / `hubSubCategories` views disable reordering (`activeCategorySlug = null`).
8. **Offline-Only Hygiene:** `app_config.dart`, `SyncService`, `UpdateService`, and `RegistrationScreen` contain network/Neon PostgreSQL references and dependencies (`dio`, `connectivity_plus`) that conflict with a strictly offline deployment if not cleanly isolated or disabled.

---

## I. Upgrade Risks

1. **Data Loss During Schema/Taxonomy Migration:** Upgrading from DB v10 to v11+ (e.g., adding folders, intention mappings, or reusable item links) risks breaking existing `is_custom = 1` items, `favorites.tile_key`, `recent_tiles.tile_key`, `communicator_tile_prefs.tile_key`, and `settings['communicator_tile_overrides_v1']` if `tile_key` formats change.
2. **Seed Overwrite Collisions:** `_seedIfNeeded()` updates all `is_custom = 0` rows and deletes any seeded slug absent from `vocabulary.json`. Altering seeded slugs would orphan `favorites`, `recent_tiles`, `communicator_tile_prefs`, and `TileOverride` entries.
3. **Speech & Bundled Audio Desynchronization:** `SentenceBuilder` resolves `sent_<hash>.mp3` by hashing/matching exact Amharic strings in `kBundledSentenceAudio`. Changing generated Amharic sentence phrasing for the 5 intentions without mapping to existing `sent_*` keys will silently degrade from human recordings to Android TTS (or silence on `om`/`ti`).
4. **Dual State / Model Fragmentation:** The codebase already carries two parallel models (`Category`/`Item`/`messageProvider` vs. `CommunicatorCategoryTile`/`CommunicationTile`/`communicatorSentenceProvider`). Adding a third model instead of consolidating will multiply provider invalidation bugs (currently 14 manual `ref.invalidate` calls in `CommunicatorScreen`).
5. **Monolithic UI Coupling:** `lib/ui/communicator_screen.dart` (2,313 lines), `lib/ui/custom_word_screen.dart` (1,817 lines), `lib/ui/communicator_widgets.dart` (1,588 lines), and `lib/data/tile_repository.dart` (1,508 lines) mix routing, business logic, and widgets, increasing regression risk when refactoring workflows.
6. **Accessibility & Motor-Plan Disruption:** Changing fixed positions of core words (`Yes / No / Help`) or shrinking touch targets below 72dp/88dp would harm existing AAC users' motor memory.
7. **InMemoryRepository / Backup Parity:** `SqliteRepository`, `InMemoryRepository`, and `exportBackup()`/`importBackup()` must all stay in sync for any new tables/columns, or Web/Desktop tests and caregiver backups will silently drop data.

---

## J. Recommended Implementation Order

1. **Phase 2 — Architecture & Data Contract Design (No Code Yet):**
   - Define the 5-intention taxonomy (`greeting`, `response`, `request`, `question`, `preference`), folder model, reusable item model, and multi-token message state.
   - Map all 306 seeded items, 18 extra tiles, 327 symbols, and 820+ bundled sentences onto the 5 intentions while preserving existing `slug`/`tile_key` identifiers.
   - Specify DB v11 additive migration (preserving v10 tables, custom items, favorites, recents, overrides) and backup schema v2.
2. **Phase 3 — Data Layer & Safe Migration (`database.dart`, `models.dart`, `repository.dart`, `tile_repository.dart`):**
   - Implement additive SQLite v11 schema (folders, folder-item/intention associations) with verified pre-migration `.bak` test coverage.
   - Update `SqliteRepository`, `InMemoryRepository`, and `exportBackup()`/`importBackup()` in lockstep; keep all existing `tile_key`s intact.
3. **Phase 4 — Communication Engine & Speech Integration (`sentence_builder.dart`, `communicator_speech_service.dart`):**
   - Extend `SentenceBuilder` with explicit support for all 5 intentions (adding `greeting`, `question`, `preference` templates) while maximizing hits against existing `kBundledSentenceAudio` (`sent_*`) and word clips.
   - Unify message state (replacing single-string replacement with composable token/phrase message state supporting append, backspace/delete-last, clear, and full-utterance speak).
4. **Phase 5 — Riverpod State Consolidation (`providers.dart`):**
   - Introduce clean intention, folder, message-builder, search, and caregiver-CRUD providers; centralize invalidation instead of scattered manual `ref.invalidate` lists.
5. **Phase 6 — Core Communicator UI & 5-Intention Workflow (`communicator_screen.dart`, `communicator_widgets.dart`):**
   - Modularize `CommunicatorScreen` into focused widgets; implement the 5-intention home navigation, reusable item grids, folders, favorites, dedicated offline search, and updated sentence bar (with token Backspace, Clear, Speak/Stop) while preserving fixed `Yes / No / Help` and responsive `CommunicatorLayoutSpec` rules.
6. **Phase 7 — Caregiver Editing Mode & Full CRUD (`custom_word_screen.dart`, folder editor, settings):**
   - Enable full CRUD for custom folders and reusable items (assignable to multiple folders/intentions) reusing existing bundled symbols/audio or custom media, while keeping PIN protection and non-destructive built-in overrides.
7. **Phase 8 — Verification & Regression Audit:**
   - Run migration tests (v9/v10 → v11 with custom data), asset integrity audit (`AssetRegistry.auditVocabulary`), offline speech fallback tests across `am`/`en`/`om`/`ti`, and responsive/high-contrast accessibility widget tests.
