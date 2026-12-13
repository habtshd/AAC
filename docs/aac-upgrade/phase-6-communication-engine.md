# Phase 6 — AAC Communication Engine Implementation Report

**Design Basis:** `docs/aac-upgrade/phase-2-architecture.md`, `docs/aac-upgrade/phase-3-asset-map.md`, `docs/aac-upgrade/phase-4-database-design.md`, `docs/aac-upgrade/phase-5-implementation.md`.  
**Scope:** Implemented the 5-intention communication engine, reusable category/tile retrieval, context-aware Amharic expression resolver, multi-token Riverpod message builder, and speech integration. No UI screens or caregiver dashboards were modified.

---

## 1. Five Communication Intentions Implemented

- **`CommunicationIntention`** (`greeting`, `response`, `request`, `question`, `preference`) exposed via `communicationIntentionsProvider`.
- **Direct Intentions (`intentionDirectTilesProvider` → `TileRepository.getDirectTilesForIntention()`):**
  - `greeting` → loads `greetings` tiles (e.g., `greetings.hello`, `greetings.thank_you`).
  - `response` → loads `responses` tiles (e.g., `home.yes`, `home.no`, `extra:resp_ok`).

---

## 2. Category Retrieval

- Multi-category intentions resolve configured categories via `intentionCategoriesProvider(intention)` → `TileRepository.getCategoriesForIntention()`:
  - **Request (7):** `feelings`, `food`, `people`, `animals`, `objects`, `places`, `body`.
  - **Question (6):** `feelings`, `food`, `people`, `animals`, `objects`, `places`.
  - **Preference (5):** `people`, `animals`, `objects`, `places`, `feelings`.
- Missing/invalid category slugs return empty lists safely without throwing.

---

## 3. Reusable Content Logic

- `intentionCategoryTilesProvider((intention: ..., categorySlug: ...))` delegates to `TileRepository.getTilesForIntentionCategory()`.
- One canonical `CommunicationTile` (e.g., `objects.phone` with `imagePath: 'symbols/phone.png'` and `audioFor('am'): 'audio/am/phone.mp3'`) appears in Request, Question, and Preference via `item_categories` + `intention_categories` without duplicating rows or physical assets.

---

## 4. Context-Aware Expression Resolver (`SentenceBuilder.resolveForIntention`)

Added `ResolvedExpression` and `SentenceBuilder.resolveForIntention()` in `lib/services/sentence_builder.dart` with strict priority and zero fabricated translations:

1. **Stored `ContextExpression` (`item_context_expressions`):** Uses explicit `text_<lang>` and `audio_<lang>` when present (`source: 'context_expression'`).
2. **`greeting` / `response`:** Uses exact existing label/override (`source: 'direct_expression'`), returning `unavailable` (`missing_label_for_language`) if absent.
3. **`request`:** Uses existing approved `SentenceBuilder.build()` templates and `kBundledSentenceAudio` (`sent_*`) mappings (`source: 'bundled_sentence'` or `'approved_template'`).
4. **`question`:** Looks up bundled `'$amLabel የት ነው'` / `'$amLabel የት ነች'` in `kBundledSentenceAudio` (e.g., `እናቴ የት ነች` → `sent_cfa9ef52.mp3`), falling back in Amharic only for approved entity/place categories (`'$amLabel የት ነው'`); otherwise returns `ResolvedExpression.unavailable(unavailableReason: 'no_question_expression')`.
5. **`preference`:** Looks up bundled `'$amTarget እወዳለሁ'` (applying `_amharicPersonObject` for people, e.g., `እናቴን እወዳለሁ` → `sent_699c91ed.mp3`), falling back in Amharic only for approved entity/place categories (`'$amTarget እወዳለሁ'`); otherwise returns `ResolvedExpression.unavailable(unavailableReason: 'no_preference_expression')`.

---

## 5. Message-Builder & Riverpod Changes (`lib/providers.dart`)

- **`tileDataVersionProvider`:** Version counter watched by `intentionCategoriesProvider`, `intentionDirectTilesProvider`, and `intentionCategoryTilesProvider` for unified refresh.
- **`MessageToken` & `CommunicationMessageState`:** Authoritative Riverpod state holding ordered `tokens`, `activeIntention`, `activeCategorySlug`, `unavailableReason`, `errorMessage`, and derived `displayText`.
- **`CommunicationEngineNotifier` (`communicationEngineProvider`):**
  - `selectIntention()` / `selectCategory()` — switches intention/category **without erasing composed `tokens`**.
  - `selectTile()` — fetches `ContextExpression` safely (`try/catch` DB errors), resolves expression, sets explicit `unavailableReason` if unavailable (without wiping `tokens`), or appends `MessageToken`, records recent usage safely, and optionally speaks immediately.
  - `deleteLast()`, `removeAt(index)`, `clear()`, `speakMessage()`, `stopSpeaking()`.

---

## 6. Speech Integration (`lib/services/communicator_speech_service.dart`)

- Added `speakResolvedExpression(ResolvedExpression)`: plays `explicitAudioPath` if present and valid (`source: 'context_recording'`), otherwise delegates to existing `speakSentence(resolved.sentence!, tile: resolved.tile)` (preserving bundled `sent_*`, word clip, `om`/`ti` non-TTS protection, and offline Android TTS fallback without playing unrelated clips).
- Added `speakResolvedSequence(List<ResolvedExpression>, {gapMs})`: speaks multi-token messages sequentially with `_sequenceGen` cancellation on rapid re-triggers or `stop()`.

---

## 7. Files Modified / Created

- `lib/data/tile_repository.dart` (modified — added `getDirectTilesForIntention()`)
- `lib/services/sentence_builder.dart` (modified — added `ResolvedExpression`, `resolveForIntention()`, extended `normalizeTemplateType()`)
- `lib/services/communicator_speech_service.dart` (modified — added `speakResolvedExpression()`, `speakResolvedSequence()`, `_sequenceGen` stop cancellation)
- `lib/providers.dart` (modified — added `tileDataVersionProvider`, intention/category/tile providers, `MessageToken`, `CommunicationMessageState`, `CommunicationEngineNotifier`, `communicationEngineProvider`)
- `test/phase6_communication_engine_test.dart` (created — 7 test groups covering intentions, categories, reuse, context expressions, message builder, speech, and error handling)

---

## 8. Actual Test Results

- **`flutter analyze` on all 5 Phase 6 files:** `No issues found!` (exit code `0`).
- **`flutter test test/phase6_communication_engine_test.dart test/phase3_sentence_builder_and_speech_test.dart`:** `15/15` tests passed (exit code `0`).
- **Full `flutter test`:** **203/203 tests passed** (exit code `0`).

---

## 9. Missing Content & Remaining Limitations

- **Unbundled Question/Preference Clips:** Question (`... የት ነው`) and Preference (`... እወዳለሁ`) phrases that lack a `sent_*` MP3 in `kBundledSentenceAudio` fall back to offline Android TTS in Amharic (`am`), and return `unavailable` in `en`/`om`/`ti` unless an explicit `ContextExpression` or bundled sentence entry exists (no fabricated translations).
- **UI Wiring Deferred to Next Phase:** `CommunicatorScreen` and `CommunicatorSentenceBar` still use the legacy `communicatorSentenceProvider` until the UI upgrade phase connects them to `communicationEngineProvider`.
