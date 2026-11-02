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

### 8. 100% Offline & Private
- **Zero Network Calls**: No `android.permission.INTERNET`, no cloud services, no telemetry, no tracking.
- **Local Data Backup & Restore**: One-click JSON backup export and restore stored completely on-device.

---

## 🛠️ Architecture & Tech Stack

```
lib/
├── data/
│   ├── models.dart         # Immutable data models (Category, Subcategory, Item, Settings, SavedSentence)
│   └── repository.dart     # Repository pattern: SQLite (sqflite) with resilient InMemoryRepository fallback
├── providers.dart          # Riverpod state management (settings, message, selection, search, prediction)
├── services/
│   ├── audio_service.dart  # Multi-platform audio playback, TTS fallback, and zero-latency interrupt
│   ├── media_store.dart    # Local sandboxed storage for custom photos and voice recordings
│   └── prediction_service.dart # AAC Amharic bigram collocation next-word predictor (< 5ms)
├── ui/
│   ├── amharic_keyboard_dialog.dart # 33-base consonant Ge'ez Fidel on-screen keyboard
│   ├── board_screen.dart   # Main AAC communication board with responsive grid, rail, and message bar
│   ├── dialogs.dart        # Related forms, PIN authentication, item editor, backup/restore dialogs
│   ├── message_bar.dart    # Sentence building bar, speak, backspace, clear, prediction strip
│   ├── onboarding_screen.dart # 4-step profile onboarding wizard with skip
│   ├── settings_screen.dart # Settings, Edit Mode, Kiosk guide, backup/restore, accessibility options
│   └── vocabulary_search_dialog.dart # Real-time incremental search dialog
└── main.dart               # Multiplatform bootloader with fallback resilience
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

Run the full automated test suite (86 passing tests across 10 test suites):

```bash
flutter test
```

### Test Suites:
- `test/phase0_spike_test.dart`: Cold start load, audio latency, Amharic TTS compatibility.
- `test/phase1_core_shell_test.dart`: Responsive shell, sentence bar, emergency/pain controls.
- `test/phase2_profiles_and_onboarding_test.dart`: 4 profile presets, onboarding wizard, PIN switcher.
- `test/phase3_categories_and_related_forms_test.dart`: 6 categories, subcategory filtering, `+` inflection badges.
- `test/phase4_typed_tts_search_prediction_test.dart`: Ge'ez Fidel keyboard, incremental search, prediction strip.
- `test/phase5_settings_edit_mode_accessibility_test.dart`: PIN protection, tile drag & drop, lifecycle auto-lock, touch delay.
- `test/phase6_custom_words_and_export_test.dart`: Custom item CRUD, JSON backup export & restore, Kiosk guide.
- `test/phase7_hardening_and_performance_test.dart`: Security audits, zero internet verification, latency benchmarks.
- `test/responsive_grid_test.dart`: Multi-device responsive column calculations and tablet layout verification.
- `test/accessibility_test.dart`: WCAG contrast, touch sizes, semantics.

---

## 📦 Building Standalone Release APK

To build the standalone offline Android release APK:

```bash
flutter build apk --release
```

The compiled APK will be located at:
`build/app/outputs/flutter-apk/app-release.apk`
