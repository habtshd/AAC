# አማርኛ AAC (Ethiopian AAC)

A production-grade, offline-first, tablet-first Amharic Augmentative and Alternative Communication (AAC) application designed for non-speaking and minimally speaking children, adolescents, adults, and individuals with speech-language impairments (including autism, cerebral palsy, Down syndrome, stroke/aphasia, and traumatic brain injury).

---

## 🌟 Key Features

### 1. Responsive & Adaptive Communication Board
- **Tablet-First & Multi-Form Factor**: Automatically adapts column counts using `LayoutBuilder` (2 to 7+ columns) across phones, foldables, small tablets (8-inch), and large tablets (10+ inch), in both portrait and landscape.
- **Basic & Advanced Layout Modes**:
  - **Basic Mode**: Larger tiles, fewer columns, expanded spacing for emerging communicators or motor challenges.
  - **Advanced Mode**: 5-column default on standard tablets (800–1099 px width), high visual density, minimized scrolling.

### 2. Fitzgerald-Key Seed Vocabulary & Inflections
- **6 Core Categories**:
  - 🏠 **መነሻ ገጽ (Home / Core Words)**: High-frequency pronouns, verbs, question words.
  - 😊 **ስሜቶች (Feelings)**: Emotional states, physical conditions, time words.
  - 🍲 **ምግብና መጠጥ (Food & Drink)**: Traditional Ethiopian foods (እንጀራ, ወጥ, ዳቦ, በግ ስጋ) and universal staples.
  - 🧸 **ዕቃዎች (Objects)**: Household furniture, clothing, utensils, personal items.
  - 👨‍👩‍👧 **ቤተሰብና ሰዎች (People & Family)**: Family members (እናት, አባት, አያት) and community helpers (ዶክተር, ፖሊስ).
  - 💬 **ማህበራዊና ሰላምታ (Social & Greetings)**: Politeness, daily greetings, conversational openers.
- **Expandable Related Forms (`+` Badge)**:
  - Tiles with grammatical variations display a purple `+` badge and open a related forms dialog on tap or long-press (e.g. `እፈልጋለሁ` $\to$ `ትፈልጋለህ`, `ትፈልጊያለሽ`, `ይፈልጋል`, `ትፈልጋለች`, `እንፈልጋለን`, `አልፈልግም`).

### 3. High-Priority Safety & Emergency Controls
- **Always-Visible Emergency ("እርዳኝ!") Button**: Instantly triggers a high-contrast visual alarm dialog and urgent audible alert ("እርዳኝ! እባካችሁ እርዳኝ!").
- **Pain Indicator ("አመመኝ")**: Quick-tap shortcut logging and speaking pain alerts for caregivers.
- **Fixed Quick-Response Panel**: One-tap access to `አዎ` (Yes), `አይ` (No), `ነው` (It is), `አይደለም` (It isn't), `እሺ` (OK), and `ለምን` (Why).

### 4. Typed TTS & Ge'ez Amharic Fidel Keyboard
- **Custom Fidel Keyboard**: Accessible 2-stage typing for motor-impaired communicators — 33 base consonants reveal an oversized 7-vowel order strip (`ä, u, i, a, e, ə, o`).
- **Incremental Search**: Sub-50ms real-time search across all Amharic and English vocabulary labels.
- **Collocation Prediction Engine**: Smart next-word prediction based on Amharic AAC n-grams (e.g. `እኔ` $\to$ `እፈልጋለሁ`, `እወዳለሁ`, `አመመኝ`; `እፈልጋለሁ` $\to$ `ውሃ`, `እንጀራ`, `እርዳኝ!`).

### 5. Caregiver Edit Mode & Tablet Security
- **4-Digit PIN Protection**: Prevents accidental changes by child users.
- **Drag-and-Drop Tile Repositioning**: Long-press and drag tiles to personalize board layout; positions persist across sessions.
- **Auto-Lock on Lifecycle Pause**: Edit Mode automatically locks whenever the app is paused, backgrounded, or screen turned off.
- **Kiosk Mode / App Pinning Guide**: In-app step-by-step tutorial for locking Android devices to the AAC app so communicators cannot accidentally exit.

### 6. User Profiles & Skippable Onboarding
- **4 Presets**: Child, Teen/Adult, Older Adult, and General AAC.
- **Zero-Barrier Setup**: 4-step wizard with an always-visible *"ዝለል: አጠቃላይ ሰሌዳ ተጠቀም (Skip: use general board)"* button.

### 7. Accessibility Engine
- **Touch-Delay (Hold-to-Select)**: Adjustable from 0 ms to 1500 ms to eliminate accidental tremor taps.
- **High-Contrast Dark Theme**: True black backgrounds (`#000000`) with high-contrast borders and text.
- **Adjustable Text Size**: 3 levels of typography scaling.
- **Target Size Compliance**: All primary touch targets exceed the $48\times 48\text{ dp}$ accessibility minimum.

### 8. Offline-First & Private
- **The board works offline**: symbols, recordings, search, next-word prediction, TTS fallback and SQLite storage need no network. There is no telemetry and no tracking.
- **Optional online features**: the update check (`lib/services/update_service.dart`), the Pro subscription and the account sync (`lib/services/subscription_service.dart`, `lib/services/sync_service.dart`) use HTTPS. The Android manifest declares `android.permission.INTERNET` for these features.
- **Local Data Backup & Restore**: One-click JSON backup export and restore stored completely on-device.

### 9. Asset Registry & Asset Audit
- **One manifest load**: `lib/services/asset_registry.dart` reads the Flutter `AssetManifest` one time and caches every `symbols/`, `audio/`, `logo/` and `seed/` path.
- **Safe path checks**: `isValidRelativeAssetPath` rejects path traversal (`..`), control characters, URL schemes and absolute paths before the app opens a file.
- **Image resolution order**: inline `data:` URI or local device file, then the tile's own `imagePath`, then a verified alias (`resp_yes` → `yes`, `resp_no` → `no`, `pain_shortcut` → `pain`, `emergency` → `emergency_help`), then the stable bare slug (`symbols/<slug>.png`).
- **Strict language audio**: `resolveAudioPath` returns a clip only from the selected language (`am`, `en`, `om`, `ti`) and never borrows a clip from another language. A missing clip falls back to device TTS.
- **Cached probes**: `AudioService` caches hits and misses, so a missing clip costs one check.
- **Offline audit**: `auditVocabulary()` returns valid, missing and invalid assets, the tiles that share one symbol, and a manual-review queue for the clips and images that are still needed.

---

## 🛠️ Architecture & Tech Stack

```
lib/
├── data/
│   ├── models.dart          # Immutable data models (tiles, categories, settings, saved sentences)
│   ├── database.dart        # SQLite (sqflite) schema and helpers
│   ├── repository.dart      # Repository pattern with resilient InMemoryRepository fallback
│   └── tile_repository.dart # Tile, home hub, request and fixed-bar queries
├── services/
│   ├── asset_registry.dart  # Asset manifest cache, safe path checks, image/audio resolution, vocabulary audit
│   ├── audio_service.dart   # Multi-platform audio playback, TTS fallback, zero-latency interrupt
│   ├── bundled_sentences*.dart # Bundled sentence text and audio index (am, en, om, ti)
│   ├── communicator_speech_service.dart # Tile-to-sentence speech and language handling
│   ├── prediction_service.dart # Amharic bigram collocation next-word predictor (< 5ms)
│   ├── sentence_builder.dart # Grammar templates and natural sentence composition
│   ├── media_store.dart     # Local sandboxed storage for custom photos and voice recordings
│   ├── tts_service.dart     # Native offline TTS channel and voice guardrails
│   ├── auth_security.dart   # Phone + PIN hashing and session checks
│   ├── trial_service.dart, subscription_service.dart # 3-month trial and Pro subscription
│   ├── sync_service.dart    # Account and device sync over HTTPS (Neon Postgres)
│   ├── update_service.dart  # In-app update check against version.json
│   ├── dedicated_mode_service.dart, device_control_service.dart # Kiosk / dedicated device controls
│   └── device_info_service.dart, web_media_picker*.dart # Device identity and platform file picker
├── providers.dart           # Riverpod state management (settings, message, selection, search, prediction)
├── app.dart, app_config.dart, main.dart # Bootloader, app shell and remote config endpoints
└── ui/
    ├── communicator_screen.dart  # Main AAC board: responsive grid, rail and message bar
    ├── communicator_widgets.dart, communicator_responsive.dart # Tiles, bars and layout rules
    ├── communicator_settings_screen.dart # Settings, Edit Mode, kiosk guide, backup/restore, access options
    ├── custom_word_screen.dart   # Caregiver word editor with photo and voice recording
    ├── sentences_page.dart       # Saved and bundled sentence list
    ├── amharic_keyboard_dialog.dart # 33-base consonant Ge'ez Fidel on-screen keyboard
    ├── symbol_widget.dart        # Symbol image loading, aliases and vector fallback painter
    ├── onboarding_screen.dart, registration_screen.dart # Profile wizard, phone + PIN sign-up
    ├── pro_subscription_page.dart, update_dialog.dart    # Pro plan and in-app update dialogs
    └── contrast.dart             # WCAG contrast helpers
```

---

## ⚡ Performance Benchmarks

| Metric | Target | Measured | Result |
|---|---|---|---|
| **Cold Start to Usable Board** | $< 1000\text{ ms}$ | **$22 - 46\text{ ms}$** init | ✅ Pass |
| **Incremental Search Response** | $< 50\text{ ms}$ | **$0.101\text{ ms}$** avg | ✅ **17x faster** |
| **Next-Word Prediction Query** | $< 5\text{ ms}$ | **$0.040\text{ ms}$** avg | ✅ **125x faster** |
| **Audio Stop / Interrupt Latency** | $< 50\text{ ms}$ | **$7\text{ ms}$** | ✅ **7x faster** |
| **Touch Target Minimum Size** | $\ge 48\times 48\text{ dp}$ | $\ge 48\times 48\text{ dp}$ | ✅ Pass |
| **Offline Security** | Zero Internet | No `INTERNET` permission | ✅ Pass |

---

## 🧪 Automated Test Suite

Run the test suite in `test/` (33 test files):

```bash
flutter test
```

### Key Test Suites:
- `test/phase2_asset_intelligence_test.dart`: Image and audio integrity (all 326 PNGs and 5,279 MP3s), path-traversal rejection, per-language audio resolution, symbol aliases, and the vocabulary asset audit.
- `test/phase8_release_pipeline_test.dart`: Android SDK targets, release signing security, Proguard keep rules, and zero-network verification.
- `test/phase7_branding_and_launch_test.dart`: Launcher icons (all 5 mipmap densities), adaptive vector layers, and native splash screens.
- `test/phase7_hardening_and_performance_test.dart`: Security audits, zero internet verification, latency benchmarks.
- `test/phase6_tablet_accessibility_test.dart`: Orientation preference, keep screen awake, WCAG AA color contrast, responsive grid.
- `test/emergency_audio_test.dart`: Transient audio focus, alert chimes, volume limits, and rapid interrupt safety.
- `test/audio_validation_test.dart`: AudioService sequential FIFO playback, missing/corrupt audio resilience, and disposal.
- `test/tts_fallback_test.dart`: Native offline Amharic TTS fallback and language voice guardrails.
- `test/contrast_test.dart`: WCAG contrast ratios for category colours and accessible text.
- `test/phase4_communicator_screens_and_responsive_test.dart`: Phone (portrait/landscape) and tablet (8-inch, 10-inch, 12-inch) responsive layouts.

---

## 🆕 Recent Changes

Latest push: `5f2e313` — "feat: add riverpod providers, services, and tests for core app architecture" (9 Dec 2026)

- Added `lib/services/asset_registry.dart`: `AssetRegistry`, `AssetRecord`, `VocabularyResourceMapping` and `AssetAuditReport`.
- Added `assetRegistryProvider` in `lib/providers.dart` and passed the registry to `AudioService`.
- `AudioService` now caches negative asset probes and uses the registry for fast existence checks.
- `AacSymbol` (`lib/ui/symbol_widget.dart`) now maps response, pain and emergency slugs to their symbol files and refuses invalid paths.
- `CommunicatorSpeechService` resolves `general_pain` to the pain clip.
- Added `test/phase2_asset_intelligence_test.dart`.

## 📦 Building for Production Release

Detailed release configuration and Google Play Store Data Safety guidelines are documented in:
- [docs/PRODUCTION_READINESS.md](file:///c:/Users/habts/Downloads/AAc/docs/PRODUCTION_READINESS.md)
- [android/RELEASE_PIPELINE.md](file:///c:/Users/habts/Downloads/AAc/android/RELEASE_PIPELINE.md)

### 1. Production Google Play App Bundle (AAB):
```bash
flutter build appbundle --release
```
Artifact location: `build/app/outputs/bundle/release/app-release.aab`

### 2. Standalone Release APK:
```bash
flutter build apk --release
```
Artifact location: `build/app/outputs/flutter-apk/app-release.apk`
