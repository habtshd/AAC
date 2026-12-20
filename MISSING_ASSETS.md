# Missing Assets & Native-Speaker Review Guide

> Generated in **Phase 1** without deleting, renaming, or overwriting any file in `assets/`.
> For every missing tile, image, or audio file below, add the exact file path listed so no code changes or renames are needed later.
>
> **Audio status (checked 20 Dec 2026).** The audio gaps this guide was written for are
> closed: every one of the 923 indexed bundled sentences now has a clip in all four
> languages, and the standalone symbol clips are complete except `mother`. What is left
> is images and tiles (sections 2 and 3), not audio. See section 7 for the male voice.

## 1. Existing `Thank you` Tile Verification

- **`greetings.thank_you` already exists** in `assets/seed/vocabulary.json` (`Thank you` / `አመሰግናለሁ` / `Galatoomi` / `የቐንየለይ`).
- Symbol present: `assets/symbols/thank_you.png`.
- Audio present in all 4 languages: `assets/audio/am/thank_you.mp3`, `assets/audio/en/thank_you.mp3`, `assets/audio/om/thank_you.mp3`, `assets/audio/ti/thank_you.mp3`.
- **Action needed:** None — it is reused directly inside `Responses` without duplication.

## 2. New Missing Tiles (Text-Only Placeholder + TTS Fallback Until Added)

All 4 labels and `sentence_override` texts below are marked **[NEEDS NATIVE-SPEAKER REVIEW]**:

| Slug | English (`en`) | Amharic (`am`) | Afaan Oromoo (`om`) | Tigrigna (`ti`) | Image File to Add | Audio Files to Record |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `maybe` | Maybe | ምናልባት | Tarii | ምናልባት | `assets/symbols/maybe.png` | `assets/audio/en/maybe.mp3`, `assets/audio/am/maybe.mp3`, `assets/audio/om/maybe.mp3`, `assets/audio/ti/maybe.mp3` |
| `i_dont_know` | I don't know | አላውቅም | Hin beeku | ኣይፈልጥን | `assets/symbols/i_dont_know.png` | `assets/audio/en/i_dont_know.mp3`, `assets/audio/am/i_dont_know.mp3`, `assets/audio/om/i_dont_know.mp3`, `assets/audio/ti/i_dont_know.mp3` |
| `break` | Break | እረፍት | Boqonnaa | ዕረፍቲ | `assets/symbols/break.png` | `assets/audio/en/break.mp3`, `assets/audio/am/break.mp3`, `assets/audio/om/break.mp3`, `assets/audio/ti/break.mp3` |
| `general_pain` | General pain | ሰውነቴን አመመኝ | Qaama na dhukkube | ሰብነተይ ኣሕሚሙኒ | `assets/symbols/general_pain.png` | `assets/audio/en/general_pain.mp3`, `assets/audio/am/general_pain.mp3`, `assets/audio/om/general_pain.mp3`, `assets/audio/ti/general_pain.mp3` |

## 3. Missing Category & Hub Symbol Images (3 files)

These Home / Hub tiles use text-only placeholder cards until you add the PNGs:

| Screen / Slot | Label (`en` / `am` / `om` / `ti`) | Image File to Add |
| :--- | :--- | :--- |
| Home Slot #2 | Requests / ጥያቄዎች / Gaaffii / ሕቶታት `[NEEDS REVIEW]` | `assets/symbols/requests.png` |
| Home Slot #8 | Phrases / ዓረፍተ ነገሮች / Himoota / ምሉእ ሓሳባት `[NEEDS REVIEW]` | `assets/symbols/phrases.png` |
| Home Slot #9 | Favorites / ተወዳጆች / Jaallatamoo / ዝፍተዉ `[NEEDS REVIEW]` | `assets/symbols/favorites.png` |

*(All other Home slots reuse `greetings.png`, `feelings.png`, `people.png`, `places.png`, `objects.png`, `actions.png`; Requests sub-tiles reuse `food.png`, `water.png`, `toilet.png`, `help_me.png`, `play.png`, `pain.png`; the fixed Yes/No/Help bar reuses `yes.png`, `no.png`, `help_me.png`.)*

## 4. Partial Audio Gaps on Existing Standalone Symbols — resolved except `mother`

These symbols/clips existed in `assets/` outside the 306 seed items. `embarrassed`,
`excited` and `emergency_help` now have clips in all four languages; only `mother` is
still unrecorded and falls back to TTS.

| Slug | Existing Symbol | Present Audio | Missing Audio Files to Record |
| :--- | :--- | :--- | :--- |
| `embarrassed` | `assets/symbols/embarrassed.png` | am, en, om, ti | *(none)* |
| `excited` | `assets/symbols/excited.png` | am, en, om, ti | *(none)* |
| `emergency_help` | `assets/symbols/emergency_help.png` | am, en, om, ti | *(none)* |
| `mother` | `assets/symbols/mother.png` | *(none — TTS fallback)* | `assets/audio/en/mother.mp3`, `assets/audio/am/mother.mp3`, `assets/audio/om/mother.mp3`, `assets/audio/ti/mother.mp3` |

## 5. Fixed Grammar Templates (`NEEDS NATIVE-SPEAKER REVIEW`)

| Template | English (`en`) | Amharic (`am`) | Afaan Oromoo (`om`) | Tigrigna (`ti`) |
| :--- | :--- | :--- | :--- | :--- |
| `request` | `I want {item}.` | `{item} እፈልጋለሁ።` | `{item} nan barbaada.` | `{item} ይደሊ።` |
| `need` | `I need {item}.` | `{item} ያስፈልገኛል።` | `{item} na barbaachisa.` | `{item} የድልየኒ።` |
| `action` | `I want to {action}.` | `{action} እፈልጋለሁ።` | `{action} nan barbaada.` | `{action} ይደሊ።` |
| `feeling` | `I feel {feeling}.` | `{feeling} ተሰማኝ።` | `{feeling} natti dhaga'ama.` | `{feeling} ይስምዓኒ።` |
| `pain` | `My {body_part} hurts.` | `{body_part} አመመኝ።` | `{body_part} na dhukkube.` | `{body_part} ኣሕሚሙኒ።` |
| `place` | `I want to go to {place}.` | `ወደ {place} መሄድ እፈልጋለሁ።` | `Gara {place} deemuu nan barbaada.` | `ናብ {place} ክኸይድ ይደሊ።` |
| `response` | `{text}` | `{text}` | `{text}` | `{text}` |

## 6. Afaan Oromoo and Tigrigna Sentence Clips — resolved

All **923** indexed bundled sentences (`kBundledSentenceAudio`) now have a clip and a
translation in every language. The 300 Oromo clips this section used to list are all on
disk — the first of them, `assets/audio/om/sent_ba7a7770.mp3` ("Ciqilee na dhukkube,
qoricha nan barbaada"), is there along with the rest — and Tigrigna is complete too.

| | Indexed sentences | Sentence clips on disk | Missing clips | Missing text |
| :--- | ---: | ---: | ---: | ---: |
| `am` | 923 | 951 (28 unindexed, below) | 0 | — |
| `en` | 923 | 923 | 0 | 0 |
| `om` | 923 | 923 | 0 | 0 |
| `ti` | 923 | 923 | 0 | 0 |

### Unindexed Amharic-Only `sent_*.mp3` Files (28 files)

These `sent_*.mp3` files exist in `assets/audio/am/` without an entry in
`kBundledSentenceAudio`, so no language indexes them and nothing plays them. They are
left in place; adding an entry (with reviewed translations) is what would bring them in.

`assets/audio/am/sent_0bea55d3.mp3`, `assets/audio/am/sent_0d89a5ad.mp3`, `assets/audio/am/sent_12f4c650.mp3`, `assets/audio/am/sent_18485e44.mp3`, `assets/audio/am/sent_1ce6a67c.mp3`, `assets/audio/am/sent_214d0ecd.mp3`, `assets/audio/am/sent_36a5b693.mp3`, `assets/audio/am/sent_3b979f80.mp3`, `assets/audio/am/sent_3be3b5f3.mp3`, `assets/audio/am/sent_42744775.mp3`, `assets/audio/am/sent_43c24d01.mp3`, `assets/audio/am/sent_465d88de.mp3`, `assets/audio/am/sent_505c02a1.mp3`, `assets/audio/am/sent_6387145e.mp3`, `assets/audio/am/sent_83b4951c.mp3`, `assets/audio/am/sent_98e61597.mp3`, `assets/audio/am/sent_a285da2e.mp3`, `assets/audio/am/sent_b20b88ea.mp3`, `assets/audio/am/sent_b3a1359d.mp3`, `assets/audio/am/sent_c2273cd1.mp3`, `assets/audio/am/sent_c25ac884.mp3`, `assets/audio/am/sent_d0e5dabc.mp3`, `assets/audio/am/sent_d91a3be9.mp3`, `assets/audio/am/sent_de5badc8.mp3`, `assets/audio/am/sent_e3b2d80a.mp3`, `assets/audio/am/sent_ea270905.mp3`, `assets/audio/am/sent_f026df01.mp3`, `assets/audio/am/sent_f149524c.mp3`

## 7. Offline Male Voices (`*_male.mp3`)

The app plays `<name>_male.mp3` next to the female clip when the male voice is picked,
with no network. English is complete. Amharic, Afaan Oromoo and Tigrigna have **no**
bundled male clips yet: until they are generated, the male voice for those three comes
from the server (Addis AI through `worker/tts.js`), which needs the internet, waits up to
2.5 s per new word and is capped at 300 clips per device per day — offline, the female
clip plays instead.

| | Tiles & words `_male` | Sentences `sent_*_male` | Status |
| :--- | ---: | ---: | :--- |
| `am` | 0 | 0 | to generate (1,416 clips) |
| `en` | 507 | 923 | complete |
| `om` | 0 | 0 | to generate (1,242 clips) |
| `ti` | 0 | 0 | to generate (1,242 clips) |

Generate the missing 3,900 clips (about 81 MB) with the same voices the server uses
(`am-nahom`, `om-bikila`, `ti-berhane`):

```
ADDIS_AI_API_KEY=... python3 scripts/generate_male_voices.py --run --lang am --lang om --lang ti
```

Run it with no flags first for a dry run with per-language counts and a size estimate.
Then verify with `python3 scripts/verify_voice_clips.py --no-stt`. Once the clips exist,
the skipped test in `test/male_voice_offline_test.dart` turns on by itself and checks
that every seed item resolves to a `_male` clip in all four languages without a single
server call.
