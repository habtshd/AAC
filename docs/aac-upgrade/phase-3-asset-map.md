# Phase 3 — AAC Asset Inventory and Content Mapping

**Sources of Truth:** `docs/aac-upgrade/phase-1-audit.md`, `docs/aac-upgrade/phase-2-architecture.md`, `assets/seed/vocabulary.json` (`version: 22`), `assets/symbols/`, `assets/audio/{am,en,om,ti}/`, `lib/services/bundled_sentences*.dart`, `lib/services/sentence_builder.dart`.  
**Scope:** Read-only asset inventory, 5-intention content mapping, gap analysis, and manual-review queue. No assets, text, database records, or code were modified.

---

## 1. Image Inventory and References

| Directory | Format | File Count | Status / Notes |
|---|---|---|---|
| `assets/symbols/` | `.png` | **326** | Primary AAC symbol library (+ 1 `.gitkeep` file). Resolved via `AssetRegistry` & `AacSymbol`. |
| `assets/logo/` | `.png` | **3** | `app_logo.png`, `app_logo_liquid_glass.png` (declared in `pubspec.yaml`), `app_logo_v2.png`. |
| **Total Images** | **PNG only** | **329** | 0 `.jpg`, `.jpeg`, `.webp`, `.svg`, `.gif`, or `.bmp` files in `assets/`. |

- **Reference Coverage:** 306/306 seed items (`categories[*].items`) and 11/11 active `communicator_tiles` (`extra:*`) resolve to valid existing PNGs (**0 missing images**, **0 placeholder symbols**).
- **Verified Alias Map (`AssetRegistry._verifiedSymbolAliases` & `AacSymbol`):** `resp_yes` → `symbols/yes.png`, `resp_no` → `symbols/no.png`, `pain_shortcut` → `symbols/pain.png`, `emergency` → `symbols/emergency_help.png`.

---

## 2. Audio Inventory and References

| Directory | Format | Total Files | Breakdown |
|---|---|---|---|
| `assets/audio/am/` | `.mp3` | **1,597** | `849` `sent_*`, `174` `conv_*`, `188` `*_rel_*` (related forms), `386` word/other clips (+ 1 `.gitkeep`). |
| `assets/audio/en/` | `.mp3` | **1,322** | `821` `sent_*`, `501` word/other clips. |
| `assets/audio/om/` | `.mp3` | **1,038** | `521` `sent_*`, `517` word/other clips. |
| `assets/audio/ti/` | `.mp3` | **1,322** | `821` `sent_*`, `501` word/other clips. |
| **Total Audio** | **MP3 only** | **5,279** | 0 `.wav`, `.aac`, `.ogg`, or `.m4a` files in `assets/`. |

- **Seed Word Audio Coverage:** **306/306 (100%)** seeded items have existing `audio/<lang>/<slug>.mp3` across all four languages (`am`, `en`, `om`, `ti`).
- **Bundled Sentence Audio (`kBundledSentenceAudio`, 821 entries):** `am`: **821/821**, `en`: **821/821**, `ti`: **821/821**, `om`: **521/821** (`300` missing Oromo `sent_*` clips).
- **Active Extra Tiles (`communicator_tiles`, 11 active):** **6/11** have direct `audio/am/<slug>.mp3`; **5/11** are missing direct `audio/am` clips (detailed in Section 7).

---

## 3. Amharic Text Inventory

| Source | Location | Records / Scope | Status |
|---|---|---|---|
| Seed Vocabulary JSON | `assets/seed/vocabulary.json` (`v22`) | **306** items in 10 `categories` (0 missing `am`), **11** active `communicator_tiles` (7 deduplicated aliases), **6** `response_items`, **29** hub/category definitions (`13` `home_grid`, `7` `words_grid`, `9` `requests_grid`). | Confirmed (primary source) |
| Bundled Sentence Map | `lib/services/bundled_sentences.dart` | **821** Amharic sentence strings mapped to `audio/am/sent_<hash>.mp3` (parallel `kBundledSentenceEn` & `bundled_sentences_i18n.dart`). | Confirmed |
| Grammar Templates & Stems | `lib/services/sentence_builder.dart` | 7 template builders + `_amharicBodyPainStems` (**22** body-part stems) + `_amharicPeopleAccusative` (**13** kinship accusative stems). | Confirmed |
| UI & Profile Strings | `lib/ui/communicator_widgets.dart`, `communicator_settings_screen.dart`, `lib/data/models.dart` | `CommunicatorStrings`, Settings localized strings, `ProfilePreset` Amharic names/descriptions. | Confirmed |
| SQLite Local Records | `<getDatabasesPath()>/aac.db` (`items`, `settings`) | Mirrors `vocabulary.json` (`is_custom = 0`) + caregiver custom items (`is_custom = 1`) + `settings['communicator_tile_overrides_v1']`. | Confirmed (runtime) |

---

## 4. Communication-Item Reusable Content Map

All 306 seed items and 11 active `communicator_tiles` keep a single canonical `tileKey` (`<cat>.<slug>` or `extra:<slug>`) with shared image and audio paths, reused across multiple intentions without duplicating files.

### Editable Content Relationship Diagram

```mermaid
flowchart TD
    Assets["Existing Asset Library (326 Symbols PNG, 5279 Audio MP3, 821 Bundled Sentences)"] --> Item["Canonical Communication Item (vocabulary.json + SQLite items)"]
    Item --> Img["Shared Image (assets/symbols/<slug>.png)"]
    Item --> Txt["Original Amharic Text (items.label_am + sentence_override_am)"]
    Item --> Aud["Shared Audio (assets/audio/am/<slug>.mp3 + sent_<hash>.mp3)"]

    Item --> Greet["Greeting (25 greetings.* + 3 sent_*)"]
    Item --> Resp["Response (home.* + extra:* + 6 response_items)"]
    Item --> Req["Request (7 Categories: 208 items + 384 sent_*)"]
    Item --> Quest["Question (6 Categories: 186 items + 73 sent_*)"]
    Item --> Pref["Preference (5 Categories: 149 items + 85 sent_*)"]

    Req --> ReqCats["Feeling, Food, People, Animals, Objects, Places, Body Parts"]
    Quest --> QCats["Feeling, Food, People, Animals, Objects, Places"]
    Pref --> PCats["People, Animals, Objects, Places, Feelings"]

    Greet --> Builder["SentenceBuilder + CommunicatorSentenceNotifier"]
    Resp --> Builder
    ReqCats --> Builder
    QCats --> Builder
    PCats --> Builder
```

### Representative Verified Mappings (Preserving Exact Original Amharic Text)

| Tile Key (`slug` / ID) | Existing Image | Original Amharic Text | Existing Audio (`am`) | Canonical Category | Target Intentions | Status |
|---|---|---|---|---|---|---|
| `greetings.thank_you` | `symbols/thank_you.png` | `አመሰግናለሁ` | `audio/am/thank_you.mp3` | `greetings` | Greeting, Response | **Confirmed** |
| `greetings.fine` | `symbols/fine.png` | `ደህና ነኝ` | `audio/am/fine.mp3` | `greetings` | Greeting, Response | **Confirmed** |
| `home.yes` | `symbols/yes.png` | `አዎ` | `audio/am/yes.mp3` | `home` (`responses`) | Response (Fixed Bar) | **Confirmed** |
| `home.no` | `symbols/no.png` | `አይ` | `audio/am/no.mp3` | `home` (`responses`) | Response (Fixed Bar) | **Confirmed** |
| `extra:resp_ok` | `symbols/resp_ok.png` | `እሺ` | `audio/am/resp_ok.mp3` | `responses` | Response | **Confirmed** |
| `feelings.happy` | `symbols/happy.png` | `ደስ አለኝ` | `audio/am/happy.mp3` | `feelings` | Request, Question, Preference | **Confirmed** |
| `food.water` | `symbols/water.png` | `ውሃ` | `audio/am/water.mp3` | `food` | Request, Question | **Confirmed** |
| `food.injera` | `symbols/injera.png` | `እንጀራ` | `audio/am/injera.mp3` | `food` | Request, Question | **Confirmed** |
| `people.mom` | `symbols/mom.png` | `እናቴ` | `audio/am/mom.mp3` | `people` | Request, Question, Preference | **Confirmed** |
| `animals.dog` | `symbols/dog.png` | `ውሻ` | `audio/am/dog.mp3` | `animals` | Request, Question, Preference | **Confirmed** |
| `objects.sweater` | `symbols/sweater.png` | `ሹራብ` | `audio/am/sweater.mp3` | `objects` | Request, Question, Preference | **Confirmed** |
| `places.toilet` | `symbols/toilet.png` | `ሽንት ቤት` | `audio/am/toilet.mp3` | `places` | Request, Question, Preference | **Confirmed** |
| `body.head` | `symbols/head.png` | `ራስ` | `audio/am/head.mp3` | `body` | Request (Body Parts) | **Confirmed** |
| `extra:maybe` | `symbols/thinking.png` | `ምናልባት` | `audio/am/maybe.mp3` *(missing)* | `responses` | Response | **Missing (Audio)** |
| `extra:general_pain` | `symbols/pain.png` | `ሰውነቴን አመመኝ` | `audio/am/general_pain.mp3` *(missing)* | `requests_pain` | Request (Body Parts) | **Uncertain (Alias Fallback)** |

---

## 5. Category Coverage Across the Five Intentions

| Intention | Category | Source Pool (`vocabulary.json`) | Item Count | Image Coverage | `audio/am` Coverage | Bundled `sent_*` Support | Coverage Status |
|---|---|---|---:|---:|---:|---:|---|
| **Greeting** | Direct Greeting Grid | `greetings.*` | 25 | 25/25 | 25/25 | 3 `sent_*` | **Available** |
| **Response** | Direct Response Grid | `home.*` (core) + `extra:resp_*`/responses + 6 `response_items` | 16+ priority (44 `home.*`, 5 `extra:*`) | 100% | 44/44 seed, 3/5 extra | 2 `sent_*` | **Partial** (`extra:maybe`, `extra:i_dont_know` lack `audio/am`) |
| **Request** | Feeling | `feelings.*` (+ 2 extra) | 27 | 27/27 | 27/27 | 384 `sent_*` across Request | **Available** |
| **Request** | Food | `food.*` | 37 | 37/37 | 37/37 | *(included above)* | **Available** |
| **Request** | People | `people.*` (+ `extra:mother`) | 32 | 32/32 | 31/32 | *(included above)* | **Partial** (`extra:mother` lacks `audio/am`) |
| **Request** | Animals | `animals.*` | 27 | 27/27 | 27/27 | *(included above)* | **Available** |
| **Request** | Objects | `objects.*` | 38 | 38/38 | 38/38 | *(included above)* | **Available** |
| **Request** | Places | `places.*` | 28 | 28/28 | 28/28 | *(included above)* | **Available** |
| **Request** | Body Parts | `body.*` (+ `extra:general_pain`) | 23 | 23/23 | 22/23 | *(included above)* | **Partial** (`extra:general_pain` uses alias fallback) |
| **Question** | Feeling, Food, People, Animals, Objects, Places | Reuses `feelings`, `food`, `people`, `animals`, `objects`, `places` | 186 seed items | 186/186 | 186/186 | 73 `sent_*` | **Available** (word clips 100%; sentence clips partial → TTS fallback) |
| **Preference** | People, Animals, Objects, Places, Feelings | Reuses `people`, `animals`, `objects`, `places`, `feelings` | 149 seed items | 149/149 | 149/149 | 85 `sent_*` | **Available** (word clips 100%; sentence clips partial → TTS fallback) |

- **Categories Without Content:** **0** — every target category has confirmed existing items, symbols, Amharic text, and Amharic word audio.
- **Note on `actions` (29 items):** Not listed as a top-level category in the 5-intention grid; all 29 items (100% image/audio) remain preserved in `vocabulary.json`/SQLite for Folders, Offline Search, and future reuse.

---

## 6. Shared Asset Analysis

- **24 PNG symbols** are intentionally shared across multiple tiles and hub folders (no physical duplication):
  - `symbols/pain.png` (4 consumers: `feelings.pain`, `extra:general_pain`, `hub:home_grid.sent_pain_help`, `hub:requests_grid.requests_pain`).
  - `symbols/happy.png` (3: `feelings.happy`, `hub:home_grid.sent_feelings`, `hub:words_grid.feelings`).
  - `symbols/calm.png` (3: `feelings.calm`, `extra:break`, `hub:requests_grid.requests_break`).
  - `symbols/please.png` (3: `greetings.please`, `hub:home_grid.sent_requests`, `hub:words_grid.requests`).
  - `symbols/hello.png` (3: `greetings.hello`, `hub:home_grid.sent_greetings_responses`, `hub:words_grid.responses`).
  - `symbols/run.png` (3: `actions.run`, `hub:home_grid.actions`, `hub:words_grid.actions`).
  - 18 additional symbols with 2 consumers each (e.g., `symbols/injera.png`, `symbols/help_me.png`, `symbols/like.png`, `symbols/toilet.png`, `symbols/go.png`, `symbols/family.png`).
- **Deduplicated Extra Tiles:** 7 of 18 `communicator_tiles` entries declare `deduplicate_with` pointing to existing seed items and are skipped by `TileRepository`, avoiding duplicate tiles.

---

## 7. Missing-Content Report

- **Images without identifiable text (11 unreferenced symbols in `assets/symbols/`):**
  - `symbols/actions.png`, `symbols/body.png`, `symbols/drank_verb.png`, `symbols/feelings.png`, `symbols/food.png`, `symbols/greetings.png`, `symbols/home.png`, `symbols/now.png`, `symbols/people.png`, `symbols/places.png`, `symbols/resp_why.png`.
  - *Note:* 8 of these match legacy category names and are strong candidates for Phase 5 category folder icons (do not delete).
- **Text without identifiable images:** **0** (all 306 seed items and 11 active extra tiles have valid images).
- **Missing Amharic Word Audio (5 active `extra:*` tiles):**
  1. `extra:maybe` (`ምናልባት`) — missing `audio/am/maybe.mp3`.
  2. `extra:i_dont_know` (`አላውቅም`) — missing `audio/am/i_dont_know.mp3`.
  3. `extra:break` (`እረፍት`) — missing `audio/am/break.mp3`.
  4. `extra:general_pain` (`ሰውነቴን አመመኝ`) — missing `audio/am/general_pain.mp3` (runtime falls back to `pain_shortcut`/`sick`).
  5. `extra:mother` (`እናት`) — missing `audio/am/mother.mp3` (`people.mom` has `audio/am/mom.mp3`).
- **Missing Oromo Bundled Sentence Audio:** **300 of 821** `sent_*` clips are absent in `assets/audio/om/` (`am`, `en`, and `ti` have 0 missing `sent_*` clips).
- **Undeclared Logo Files:** `assets/logo/app_logo.png` and `assets/logo/app_logo_v2.png` exist on disk while `pubspec.yaml` only declares `assets/logo/app_logo_liquid_glass.png`.

---

## 8. Broken-Reference Report

- **Broken Image Paths:** **0** across all 306 seed items, 11 active extra tiles, and 29 hub category tiles.
- **Broken Seed Word Audio Paths (`categories[*].items`):** **0** across `am`, `en`, `om`, `ti`.
- **Broken Bundled Sentence Paths (`kBundledSentenceAudio` in `am`):** **0** (`821/821` exist).
- **Implicit Missing Paths on `extra:*` Tiles:** The 5 `extra:*` tiles listed in Section 7 have no explicit `audio_by_lang.am` file on disk and fail bare-slug lookup (`audio/am/<slug>.mp3`), relying on alias fallback or TTS.
- **Empty Fields in `response_items` (6 entries):** `resp_yes`, `resp_no`, `resp_is`, `resp_is_not`, `resp_ok`, `resp_why` have empty `symbol` and `audio` fields in `vocabulary.json` (resolved at runtime only via `AssetRegistry` alias rules or `extra:*`/`home.*` equivalents).

---

## 9. Uncertain Associations Requiring Manual Review

| Category | Count | Details & Recommended Review Action |
|---|---:|---|
| **`sentence_override.needs_native_review`** | **47** | Seed items explicitly marked `needs_native_review: true` in `vocabulary.json`; review Amharic/multilingual phrasing with a native speaker before locking Phase 4 templates. |
| **Unreferenced `audio/am/conv_*.mp3`** | **174** | Conversation-turn audio clips present on disk with no reference in `vocabulary.json` or `bundled_sentences.dart`; confirm whether reserved for future dialogue mode. |
| **Unreferenced `audio/am/sent_*.mp3`** | **28** | 849 `sent_*` files exist in `assets/audio/am/` vs. 821 entries in `kBundledSentenceAudio`; verify if 28 clips belong to superseded or unmapped Amharic sentences. |
| **Unreferenced `audio/am/*.mp3` (word/other)** | **74** | Word/related clips not matched by current 306 seed slugs or `*_rel_*` indices; review before recording any new audio (some may already cover `extra:*` concepts under alternate filenames). |
| **Unreferenced `assets/symbols/*.png`** | **11** | Legacy category/verb/response symbols (`actions.png`, `body.png`, `feelings.png`, `food.png`, `greetings.png`, `home.png`, `people.png`, `places.png`, `drank_verb.png`, `now.png`, `resp_why.png`); verify suitability as 5-intention category icons. |
| **Potential Semantic Overlap (`people.mom` vs. `extra:mother`)** | **1 pair** | `people.mom` (`እናቴ`, `symbols/mom.png`, `audio/am/mom.mp3`) vs. `extra:mother` (`እናት`, `symbols/mother.png`, missing `audio/am/mother.mp3`); confirm whether both are needed or should be deduplicated. |
