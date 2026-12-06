# Missing Assets & Native-Speaker Review Guide

> Generated in **Phase 1** without deleting, renaming, or overwriting any file in `assets/`.
> For every missing tile, image, or audio file below, add the exact file path listed so no code changes or renames are needed later.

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

## 4. Partial Audio Gaps on Existing Standalone Symbols

These symbols/clips already existed in `assets/` outside the 306 seed items (`embarrassed`, `excited`, `mother`, `emergency_help`, etc.), so the languages without MP3 clips use TTS fallback until recorded:

| Slug | Existing Symbol | Present Audio | Missing Audio Files to Record |
| :--- | :--- | :--- | :--- |
| `embarrassed` | `assets/symbols/embarrassed.png` | `audio/am/embarrassed.mp3` | `assets/audio/en/embarrassed.mp3`, `assets/audio/om/embarrassed.mp3`, `assets/audio/ti/embarrassed.mp3` |
| `excited` | `assets/symbols/excited.png` | `audio/am/excited.mp3` | `assets/audio/en/excited.mp3`, `assets/audio/om/excited.mp3`, `assets/audio/ti/excited.mp3` |
| `mother` | `assets/symbols/mother.png` | *(none — TTS fallback)* | `assets/audio/en/mother.mp3`, `assets/audio/am/mother.mp3`, `assets/audio/om/mother.mp3`, `assets/audio/ti/mother.mp3` |
| `emergency_help` | `assets/symbols/emergency_help.png` | `audio/am/emergency_help.mp3` | `assets/audio/en/emergency_help.mp3`, `assets/audio/om/emergency_help.mp3`, `assets/audio/ti/emergency_help.mp3` |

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

## 6. Missing Afaan Oromoo (`om`) Sentence Clips

- **Indexed bundled sentences (`kBundledSentenceAudio`)**: `821` total
- **Existing `assets/audio/om/sent_*.mp3` files on disk**: `521` (`1038` total `.mp3` files in `assets/audio/om/` including words & grammar)
- **Missing Oromo clips from `kBundledSentenceAudio`**: **`300`** (existing Oromo text shown from `kBundledSentenceOm`; zero translations invented)

| # | Audio File to Record | Existing Oromo Text (`kBundledSentenceOm`) | English Text (`kBundledSentenceEn`) | Amharic Key |
| ---: | :--- | :--- | :--- | :--- |
| 1 | `assets/audio/om/sent_ba7a7770.mp3` | Ciqilee na dhukkube, qoricha nan barbaada | My elbow hurts, I need medicine | ክርኔን አመመኝ መድሃኒት እፈልጋለሁ |
| 2 | `assets/audio/om/sent_3101b6f4.mp3` | Kittifoo nyaachuu nan barbaada | I want to eat kitfo | ክትፎ መብላት እፈልጋለሁ |
| 3 | `assets/audio/om/sent_06f62d96.mp3` | Kittifoo nyaadheera | I ate kitfo | ክትፎ በላሁ |
| 4 | `assets/audio/om/sent_d7786c59.mp3` | Kittifoo nan barbaada | I want kitfo | ክትፎ እፈልጋለሁ |
| 5 | `assets/audio/om/sent_a91d23aa.mp3` | Irree na dhukkube | My arm hurts | ክንዴን አመመኝ |
| 6 | `assets/audio/om/sent_d4d57cd5.mp3` | Irree na dhukkube, qoricha nan barbaada | My arm hurts, I need medicine | ክንዴን አመመኝ መድሃኒት እፈልጋለሁ |
| 7 | `assets/audio/om/sent_96bae724.mp3` | Irree na dhukkube, maaloo na gargaari | My arm hurts, please help me | ክንዴን አመመኝ እባክህ እርዳኝ |
| 8 | `assets/audio/om/sent_8098bf99.mp3` | Kutaa eessa dha? | Where is the room? | ክፍል የት ነው |
| 9 | `assets/audio/om/sent_f523b628.mp3` | Kubbaa argeera | I saw a ball | ኳስ አየሁ |
| 10 | `assets/audio/om/sent_a01a233c.mp3` | Kubbaa nan barbaada | I want a ball | ኳስ እፈልጋለሁ |
| 11 | `assets/audio/om/sent_fccf071b.mp3` | Aannan nan barbaada | I want milk | ወተት እፈልጋለሁ |
| 12 | `assets/audio/om/sent_b17f7651.mp3` | Aannan dhugeera | I drank milk | ወተት ጠጣሁ |
| 13 | `assets/audio/om/sent_5b5270d0.mp3` | Teessoo argeera | I saw a chair | ወንበር አየሁ |
| 14 | `assets/audio/om/sent_5dd06534.mp3` | Teessoo nan barbaada | I want a chair | ወንበር እፈልጋለሁ |
| 15 | `assets/audio/om/sent_f110f459.mp3` | Muca dhiiraa dhufe | The boy came | ወንድ ልጅ መጣ |
| 16 | `assets/audio/om/sent_38bc9749.mp3` | Muca dhiiraa eessa dha? | Where is the boy? | ወንድ ልጅ የት ነው |
| 17 | `assets/audio/om/sent_02cc35d2.mp3` | Muca dhiiraa nan jaalladha | I love the boy | ወንድ ልጅን እወዳለሁ |
| 18 | `assets/audio/om/sent_7ab0be57.mp3` | Muca dhiiraa nan barbaada | I want the boy | ወንድ ልጅን እፈልጋለሁ |
| 19 | `assets/audio/om/sent_0f5d31a9.mp3` | Nama dhiiraa dhufe | The man came | ወንድ መጣ |
| 20 | `assets/audio/om/sent_62ef1945.mp3` | Akaakayyuu koo dhufe | My grandfather came | ወንድ አያቴ መጣ |
| 21 | `assets/audio/om/sent_447891f5.mp3` | Akaakayyuu koo eessa dha? | Where is my grandfather? | ወንድ አያቴ የት ነው |
| 22 | `assets/audio/om/sent_86098856.mp3` | Akaakayyuu koo nan jaalladha | I love my grandfather | ወንድ አያቴን እወዳለሁ |
| 23 | `assets/audio/om/sent_a32ea51b.mp3` | Akaakayyuu koo nan barbaada | I want my grandfather | ወንድ አያቴን እፈልጋለሁ |
| 24 | `assets/audio/om/sent_bda16319.mp3` | Nama dhiiraa eessa dha? | Where is the man? | ወንድ የት ነው |
| 25 | `assets/audio/om/sent_9f38e2bc.mp3` | Obboleessa koo dhufe | My brother came | ወንድሜ መጣ |
| 26 | `assets/audio/om/sent_6094e40a.mp3` | Obboleessa koo eessa dha? | Where is my brother? | ወንድሜ የት ነው |
| 27 | `assets/audio/om/sent_cdab8baf.mp3` | Obboleessa koo nan jaalladha | I love my brother | ወንድሜን እወዳለሁ |
| 28 | `assets/audio/om/sent_e738bd02.mp3` | Nama dhiiraa nan jaalladha | I love the man | ወንድን እወዳለሁ |
| 29 | `assets/audio/om/sent_a5d90147.mp3` | Nama dhiiraa nan barbaada | I want the man | ወንድን እፈልጋለሁ |
| 30 | `assets/audio/om/sent_bae0d28d.mp3` | Hospitaala deemeera | I went to the hospital | ወደ ሆስፒታል ሄድኩኝ |
| 31 | `assets/audio/om/sent_547db8cf.mp3` | Kottaa gara hospitaala deemna | Let's go to the hospital | ወደ ሆስፒታል እንሂድ |
| 32 | `assets/audio/om/sent_b9c143e0.mp3` | Masjiida deemeera | I went to the mosque | ወደ መስጊድ ሄድኩኝ |
| 33 | `assets/audio/om/sent_57d475b6.mp3` | Masjiida deemuu nan barbaada | I want to go to the mosque | ወደ መስጊድ መሄድ እፈልጋለሁ |
| 34 | `assets/audio/om/sent_5022667a.mp3` | Kottaa gara masjiida deemna | Let's go to the mosque | ወደ መስጊድ እንሂድ |
| 35 | `assets/audio/om/sent_da915664.mp3` | Paarkii deemeera | I went to the park | ወደ መናፈሻ ሄድኩኝ |
| 36 | `assets/audio/om/sent_4ec65072.mp3` | Paarkii deemuu nan barbaada | I want to go to the park | ወደ መናፈሻ መሄድ እፈልጋለሁ |
| 37 | `assets/audio/om/sent_6b06c42e.mp3` | Kottaa gara paarkii deemna | Let's go to the park | ወደ መናፈሻ እንሂድ |
| 38 | `assets/audio/om/sent_0a4ccf86.mp3` | Ganda deemeera | I went to the village | ወደ መንደር ሄድኩኝ |
| 39 | `assets/audio/om/sent_1c38936c.mp3` | Ganda deemuu nan barbaada | I want to go to the village | ወደ መንደር መሄድ እፈልጋለሁ |
| 40 | `assets/audio/om/sent_25d604dc.mp3` | Kottaa gara ganda deemna | Let's go to the village | ወደ መንደር እንሂድ |
| 41 | `assets/audio/om/sent_e9514a84.mp3` | Mana qorichaa deemeera | I went to the pharmacy | ወደ መድኃኒት ቤት ሄድኩኝ |
| 42 | `assets/audio/om/sent_ccc5cc12.mp3` | Mana qorichaa deemuu nan barbaada | I want to go to the pharmacy | ወደ መድኃኒት ቤት መሄድ እፈልጋለሁ |
| 43 | `assets/audio/om/sent_346ef4ce.mp3` | Kottaa gara mana qorichaa deemna | Let's go to the pharmacy | ወደ መድኃኒት ቤት እንሂድ |
| 44 | `assets/audio/om/sent_a8ac7cc4.mp3` | Bakka taphaa deemeera | I went to the playground | ወደ መጫወቻ ቦታ ሄድኩኝ |
| 45 | `assets/audio/om/sent_d7d3fbd2.mp3` | Bakka taphaa deemuu nan barbaada | I want to go to the playground | ወደ መጫወቻ ቦታ መሄድ እፈልጋለሁ |
| 46 | `assets/audio/om/sent_e211ae0e.mp3` | Kottaa gara bakka taphaa deemna | Let's go to the playground | ወደ መጫወቻ ቦታ እንሂድ |
| 47 | `assets/audio/om/sent_b4eea7f7.mp3` | Mana qulqullinaa deemeera | I went to the restroom | ወደ መጸዳጃ ቤት ሄድኩኝ |
| 48 | `assets/audio/om/sent_969464c5.mp3` | Kottaa gara mana qulqullinaa deemna | Let's go to the restroom | ወደ መጸዳጃ ቤት እንሂድ |
| 49 | `assets/audio/om/sent_758e1aab.mp3` | Kushinaa deemeera | I went to the kitchen | ወደ ማብሰያ ቤት ሄድኩኝ |
| 50 | `assets/audio/om/sent_3e86f7c5.mp3` | Kushinaa deemuu nan barbaada | I want to go to the kitchen | ወደ ማብሰያ ቤት መሄድ እፈልጋለሁ |
| 51 | `assets/audio/om/sent_fda6bef9.mp3` | Kottaa gara kushinaa deemna | Let's go to the kitchen | ወደ ማብሰያ ቤት እንሂድ |
| 52 | `assets/audio/om/sent_026af18b.mp3` | Mana nyaataa deemeera | I went to the restaurant | ወደ ምግብ ቤት ሄድኩኝ |
| 53 | `assets/audio/om/sent_6153b225.mp3` | Mana nyaataa deemuu nan barbaada | I want to go to the restaurant | ወደ ምግብ ቤት መሄድ እፈልጋለሁ |
| 54 | `assets/audio/om/sent_e5ec2b59.mp3` | Kottaa gara mana nyaataa deemna | Let's go to the restaurant | ወደ ምግብ ቤት እንሂድ |
| 55 | `assets/audio/om/sent_48a754e4.mp3` | Suuqii deemeera | I went to the shop | ወደ ሱቅ ሄድኩኝ |
| 56 | `assets/audio/om/sent_bada61f2.mp3` | Suuqii deemuu nan barbaada | I want to go to the shop | ወደ ሱቅ መሄድ እፈልጋለሁ |
| 57 | `assets/audio/om/sent_e2bf34ae.mp3` | Kottaa gara suuqii deemna | Let's go to the shop | ወደ ሱቅ እንሂድ |
| 58 | `assets/audio/om/sent_e55c698f.mp3` | Siinimaa deemeera | I went to the cinema | ወደ ሲኒማ ሄድኩኝ |
| 59 | `assets/audio/om/sent_841f2931.mp3` | Siinimaa deemuu nan barbaada | I want to go to the cinema | ወደ ሲኒማ መሄድ እፈልጋለሁ |
| 60 | `assets/audio/om/sent_5ffe7b9d.mp3` | Kottaa gara siinimaa deemna | Let's go to the cinema | ወደ ሲኒማ እንሂድ |
| 61 | `assets/audio/om/sent_469816bc.mp3` | Istaadiyeemii deemeera | I went to the stadium | ወደ ስታዲየም ሄድኩኝ |
| 62 | `assets/audio/om/sent_833abd8a.mp3` | Istaadiyeemii deemuu nan barbaada | I want to go to the stadium | ወደ ስታዲየም መሄድ እፈልጋለሁ |
| 63 | `assets/audio/om/sent_54865686.mp3` | Kottaa gara istaadiyeemii deemna | Let's go to the stadium | ወደ ስታዲየም እንሂድ |
| 64 | `assets/audio/om/sent_6f689ed1.mp3` | Mana fincaanii deemeera | I went to the toilet | ወደ ሽንት ቤት ሄድኩኝ |
| 65 | `assets/audio/om/sent_069bbd8b.mp3` | Mana fincaanii deemuu nan barbaada | I want to go to the toilet | ወደ ሽንት ቤት መሄድ እፈልጋለሁ |
| 66 | `assets/audio/om/sent_39085cb3.mp3` | Kottaa gara mana fincaanii deemna | Let's go to the toilet | ወደ ሽንት ቤት እንሂድ |
| 67 | `assets/audio/om/sent_22c15468.mp3` | Baankii deemeera | I went to the bank | ወደ ባንክ ሄድኩኝ |
| 68 | `assets/audio/om/sent_6650785e.mp3` | Baankii deemuu nan barbaada | I want to go to the bank | ወደ ባንክ መሄድ እፈልጋለሁ |
| 69 | `assets/audio/om/sent_c8c8d122.mp3` | Kottaa gara baankii deemna | Let's go to the bank | ወደ ባንክ እንሂድ |
| 70 | `assets/audio/om/sent_3f2098a6.mp3` | Mana kitaabaa deemeera | I went to the library | ወደ ቤተ መጻሕፍት ሄድኩኝ |
| 71 | `assets/audio/om/sent_8dfaad0c.mp3` | Mana kitaabaa deemuu nan barbaada | I want to go to the library | ወደ ቤተ መጻሕፍት መሄድ እፈልጋለሁ |
| 72 | `assets/audio/om/sent_81be1d7c.mp3` | Kottaa gara mana kitaabaa deemna | Let's go to the library | ወደ ቤተ መጻሕፍት እንሂድ |
| 73 | `assets/audio/om/sent_517c05e2.mp3` | Mana kiristaanaa deemeera | I went to church | ወደ ቤተክርስቲያን ሄድኩኝ |
| 74 | `assets/audio/om/sent_2d6f82a0.mp3` | Mana kiristaanaa deemuu nan barbaada | I want to go to church | ወደ ቤተክርስቲያን መሄድ እፈልጋለሁ |
| 75 | `assets/audio/om/sent_9c93b378.mp3` | Kottaa gara mana kiristaanaa deemna | Let's go to church | ወደ ቤተክርስቲያን እንሂድ |
| 76 | `assets/audio/om/sent_99278a92.mp3` | Mana deemeera | I went home | ወደ ቤት ሄድኩኝ |
| 77 | `assets/audio/om/sent_f5c9dea8.mp3` | Kottaa gara mana deemna | Let's go home | ወደ ቤት እንሂድ |
| 78 | `assets/audio/om/sent_58894f56.mp3` | Mana barumsaa deemeera | I went to school | ወደ ትምህርት ቤት ሄድኩኝ |
| 79 | `assets/audio/om/sent_f5fa412c.mp3` | Kottaa gara mana barumsaa deemna | Let's go to school | ወደ ትምህርት ቤት እንሂድ |
| 80 | `assets/audio/om/sent_9f6b1d5f.mp3` | Buufata xiyyaaraa deemeera | I went to the airport | ወደ አውሮፕላን ማረፊያ ሄድኩኝ |
| 81 | `assets/audio/om/sent_7e0f4841.mp3` | Buufata xiyyaaraa deemuu nan barbaada | I want to go to the airport | ወደ አውሮፕላን ማረፊያ መሄድ እፈልጋለሁ |
| 82 | `assets/audio/om/sent_9617cc6d.mp3` | Kottaa gara buufata xiyyaaraa deemna | Let's go to the airport | ወደ አውሮፕላን ማረፊያ እንሂድ |
| 83 | `assets/audio/om/sent_339be968.mp3` | Buufata otobusii deemeera | I went to the bus stop | ወደ አውቶቡስ ማቆሚያ ሄድኩኝ |
| 84 | `assets/audio/om/sent_a47a4d5e.mp3` | Buufata otobusii deemuu nan barbaada | I want to go to the bus stop | ወደ አውቶቡስ ማቆሚያ መሄድ እፈልጋለሁ |
| 85 | `assets/audio/om/sent_d9a36622.mp3` | Kottaa gara buufata otobusii deemna | Let's go to the bus stop | ወደ አውቶቡስ ማቆሚያ እንሂድ |
| 86 | `assets/audio/om/sent_8e430966.mp3` | Magaalaa deemeera | I went to the city | ወደ ከተማ ሄድኩኝ |
| 87 | `assets/audio/om/sent_e4d6194c.mp3` | Magaalaa deemuu nan barbaada | I want to go to the city | ወደ ከተማ መሄድ እፈልጋለሁ |
| 88 | `assets/audio/om/sent_d367343c.mp3` | Kottaa gara magaalaa deemna | Let's go to the city | ወደ ከተማ እንሂድ |
| 89 | `assets/audio/om/sent_b49caf42.mp3` | Kutaa deemeera | I went to the room | ወደ ክፍል ሄድኩኝ |
| 90 | `assets/audio/om/sent_c3d82000.mp3` | Kutaa deemuu nan barbaada | I want to go to the room | ወደ ክፍል መሄድ እፈልጋለሁ |
| 91 | `assets/audio/om/sent_2c8524d8.mp3` | Kottaa gara kutaa deemna | Let's go to the room | ወደ ክፍል እንሂድ |
| 92 | `assets/audio/om/sent_ed5fefcf.mp3` | Iddoo daakaa deemeera | I went to the swimming pool | ወደ የመዋኛ ገንዳ ሄድኩኝ |
| 93 | `assets/audio/om/sent_db661ef1.mp3` | Iddoo daakaa deemuu nan barbaada | I want to go to the swimming pool | ወደ የመዋኛ ገንዳ መሄድ እፈልጋለሁ |
| 94 | `assets/audio/om/sent_db5a56dd.mp3` | Kottaa gara iddoo daakaa deemna | Let's go to the swimming pool | ወደ የመዋኛ ገንዳ እንሂድ |
| 95 | `assets/audio/om/sent_81fe6f2d.mp3` | Iddoo biqiltuu deemeera | I went to the garden | ወደ የአትክልት ቦታ ሄድኩኝ |
| 96 | `assets/audio/om/sent_197e81cf.mp3` | Iddoo biqiltuu deemuu nan barbaada | I want to go to the garden | ወደ የአትክልት ቦታ መሄድ እፈልጋለሁ |
| 97 | `assets/audio/om/sent_fd4fd0ef.mp3` | Kottaa gara iddoo biqiltuu deemna | Let's go to the garden | ወደ የአትክልት ቦታ እንሂድ |
| 98 | `assets/audio/om/sent_e9bb5d8f.mp3` | Paarkii bineensotaa deemeera | I went to the zoo | ወደ የእንስሳት መካነ-አራዊት ሄድኩኝ |
| 99 | `assets/audio/om/sent_94231d31.mp3` | Paarkii bineensotaa deemuu nan barbaada | I want to go to the zoo | ወደ የእንስሳት መካነ-አራዊት መሄድ እፈልጋለሁ |
| 100 | `assets/audio/om/sent_645d6f9d.mp3` | Kottaa gara paarkii bineensotaa deemna | Let's go to the zoo | ወደ የእንስሳት መካነ-አራዊት እንሂድ |
| 101 | `assets/audio/om/sent_c9fd473a.mp3` | Riqicha deemeera | I went to the bridge | ወደ ድልድይ ሄድኩኝ |
| 102 | `assets/audio/om/sent_d2092118.mp3` | Riqicha deemuu nan barbaada | I want to go to the bridge | ወደ ድልድይ መሄድ እፈልጋለሁ |
| 103 | `assets/audio/om/sent_32e68130.mp3` | Kottaa gara riqicha deemna | Let's go to the bridge | ወደ ድልድይ እንሂድ |
| 104 | `assets/audio/om/sent_2d7e6445.mp3` | Gabaa deemeera | I went to the market | ወደ ገበያ ሄድኩኝ |
| 105 | `assets/audio/om/sent_915749a7.mp3` | Gabaa deemuu nan barbaada | I want to go to the market | ወደ ገበያ መሄድ እፈልጋለሁ |
| 106 | `assets/audio/om/sent_d020a127.mp3` | Kottaa gara gabaa deemna | Let's go to the market | ወደ ገበያ እንሂድ |
| 107 | `assets/audio/om/sent_59895a4d.mp3` | Mana poostaa deemeera | I went to the post office | ወደ ፖስታ ቤት ሄድኩኝ |
| 108 | `assets/audio/om/sent_2ef37d6f.mp3` | Mana poostaa deemuu nan barbaada | I want to go to the post office | ወደ ፖስታ ቤት መሄድ እፈልጋለሁ |
| 109 | `assets/audio/om/sent_4b68c28f.mp3` | Kottaa gara mana poostaa deemna | Let's go to the post office | ወደ ፖስታ ቤት እንሂድ |
| 110 | `assets/audio/om/sent_17cb4bc7.mp3` | Ittoo nyaachuu nan barbaada | I want to eat stew | ወጥ መብላት እፈልጋለሁ |
| 111 | `assets/audio/om/sent_a98000d1.mp3` | Ittoo nyaadheera | I ate stew | ወጥ በላሁ |
| 112 | `assets/audio/om/sent_1ce5169c.mp3` | Ittoo nan barbaada | I want stew | ወጥ እፈልጋለሁ |
| 113 | `assets/audio/om/sent_27eace99.mp3` | Simbirroo bareedaa dha | The bird is cute | ወፍ ቆንጆ ነው |
| 114 | `assets/audio/om/sent_11952b19.mp3` | Simbirroo argeera | I saw a bird | ወፍ አየሁ |
| 115 | `assets/audio/om/sent_3999d16e.mp3` | Simbirroo nan jaalladha | I love birds | ወፍ እወዳለሁ |
| 116 | `assets/audio/om/sent_622ec4c6.mp3` | Bishaan dhuguu nan barbaada | I want to drink water | ውሃ መጠጣት እፈልጋለሁ |
| 117 | `assets/audio/om/sent_ca20d423.mp3` | Bishaan dhugeera | I drank water | ውሃ ጠጣሁ |
| 118 | `assets/audio/om/sent_3432abc7.mp3` | Saree bareedaa dha | The dog is cute | ውሻ ቆንጆ ነው |
| 119 | `assets/audio/om/sent_195f3d17.mp3` | Saree argeera | I saw a dog | ውሻ አየሁ |
| 120 | `assets/audio/om/sent_a689a2b4.mp3` | Saree nan jaalladha | I love dogs | ውሻ እወዳለሁ |
| 121 | `assets/audio/om/sent_a2f055de.mp3` | Ija na dhukkube | My eye hurts | ዐይኔን አመመኝ |
| 122 | `assets/audio/om/sent_bde32651.mp3` | Ija na dhukkube, qoricha nan barbaada | My eye hurts, I need medicine | ዐይኔን አመመኝ መድሃኒት እፈልጋለሁ |
| 123 | `assets/audio/om/sent_ce0cd098.mp3` | Ija na dhukkube, maaloo na gargaari | My eye hurts, please help me | ዐይኔን አመመኝ እባክህ እርዳኝ |
| 124 | `assets/audio/om/sent_8f653069.mp3` | Qurxummii bareedaa dha | The fish is cute | ዓሣ ቆንጆ ነው |
| 125 | `assets/audio/om/sent_1dc31ec9.mp3` | Qurxummii argeera | I saw a fish | ዓሣ አየሁ |
| 126 | `assets/audio/om/sent_ba60cc3e.mp3` | Qurxummii nan jaalladha | I love fish | ዓሣ እወዳለሁ |
| 127 | `assets/audio/om/sent_9e47deb2.mp3` | Eegduu eessa dha? | Where is the guard? | ዘበኛ የት ነው |
| 128 | `assets/audio/om/sent_c3fcaa07.mp3` | Eegduu nan jaalladha | I love the guard | ዘበኛን እወዳለሁ |
| 129 | `assets/audio/om/sent_cb6b0ebc.mp3` | Eegduu nan barbaada | I want the guard | ዘበኛን እፈልጋለሁ |
| 130 | `assets/audio/om/sent_6bc9467b.mp3` | Har'a tasgabbaa'eera | I am calm today | ዛሬ ረጋ ብያለሁ |
| 131 | `assets/audio/om/sent_654d11ab.mp3` | Har'a beela'eera | I am hungry today | ዛሬ ራበኝ |
| 132 | `assets/audio/om/sent_4cf26fea.mp3` | Har'a aareera | I am angry today | ዛሬ ተናደድኩኝ |
| 133 | `assets/audio/om/sent_64fbb350.mp3` | Har'a burjaaja'eera | I am confused today | ዛሬ ተደናገርኩ |
| 134 | `assets/audio/om/sent_b7c75a43.mp3` | Har'a ajaa'ibsiifadheera | I am surprised today | ዛሬ ተገረምኩ |
| 135 | `assets/audio/om/sent_e9574cd7.mp3` | Har'a yaadda'eera | I am nervous today | ዛሬ ተጨነኩ |
| 136 | `assets/audio/om/sent_6adc73fa.mp3` | Har'a gaddeera | I am sad today | ዛሬ አዘንኩኝ |
| 137 | `assets/audio/om/sent_7313a286.mp3` | Har'a qaana'eera | I am shy today | ዛሬ አፈርኩኝ |
| 138 | `assets/audio/om/sent_dc22f519.mp3` | Har'a hirribni na qabe | I am sleepy today | ዛሬ እንቅልፌ መጣ |
| 139 | `assets/audio/om/sent_a19e5d04.mp3` | Har'a yaadaan jira | I am thinking today | ዛሬ እያሰብኩኝ ነው |
| 140 | `assets/audio/om/sent_ab3e6e60.mp3` | Har'a booneera | I am proud today | ዛሬ ኮራሁ |
| 141 | `assets/audio/om/sent_27815cad.mp3` | Har'a gammadeera | I am happy today | ዛሬ ደስ አለኝ |
| 142 | `assets/audio/om/sent_3d39d8ba.mp3` | Har'a nuffeera | I am bored today | ዛሬ ደበረኝ |
| 143 | `assets/audio/om/sent_a62ff631.mp3` | Har'a dadhabbeera | I am tired today | ዛሬ ደከመኝ |
| 144 | `assets/audio/om/sent_8a555c76.mp3` | Har'a dheebodheera | I am thirsty today | ዛሬ ጠማኝ |
| 145 | `assets/audio/om/sent_878bdfcd.mp3` | Har'a sodaadheera | I am scared today | ዛሬ ፈራሁኝ |
| 146 | `assets/audio/om/sent_a381b772.mp3` | Arba bareedaa dha | The elephant is cute | ዝሆን ቆንጆ ነው |
| 147 | `assets/audio/om/sent_e397bd98.mp3` | Arba argeera | I saw an elephant | ዝሆን አየሁ |
| 148 | `assets/audio/om/sent_8f0b8417.mp3` | Arba nan jaalladha | I love elephants | ዝሆን እወዳለሁ |
| 149 | `assets/audio/om/sent_a7ba34ca.mp3` | Iddoo daakaa eessa dha? | Where is the swimming pool? | የመዋኛ ገንዳ የት ነው |
| 150 | `assets/audio/om/sent_3b75fa0c.mp3` | Harree diidaa bareedaa dha | The zebra is cute | የሜዳ አህያ ቆንጆ ነው |
| 151 | `assets/audio/om/sent_af37ffaa.mp3` | Harree diidaa argeera | I saw a zebra | የሜዳ አህያ አየሁ |
| 152 | `assets/audio/om/sent_97a462a9.mp3` | Harree diidaa nan jaalladha | I love zebras | የሜዳ አህያ እወዳለሁ |
| 153 | `assets/audio/om/sent_8c12fd35.mp3` | Ittoo misiraa nyaachuu nan barbaada | I want to eat lentil stew | የምስር ወጥ መብላት እፈልጋለሁ |
| 154 | `assets/audio/om/sent_aea8972f.mp3` | Ittoo misiraa nyaadheera | I ate lentil stew | የምስር ወጥ በላሁ |
| 155 | `assets/audio/om/sent_54d70ffa.mp3` | Ittoo misiraa nan barbaada | I want lentil stew | የምስር ወጥ እፈልጋለሁ |
| 156 | `assets/audio/om/sent_bce90bcc.mp3` | Iddoo biqiltuu eessa dha? | Where is the garden? | የአትክልት ቦታ የት ነው |
| 157 | `assets/audio/om/sent_8654ecb7.mp3` | Ilma adaadaa dhufe | My cousin came | የአክስቴ ልጅ መጣ |
| 158 | `assets/audio/om/sent_e287fb93.mp3` | Ilma adaadaa eessa dha? | Where is my cousin? | የአክስቴ ልጅ የት ነው |
| 159 | `assets/audio/om/sent_e9c29598.mp3` | Ilma adaadaa nan jaalladha | I love my cousin | የአክስቴ ልጅን እወዳለሁ |
| 160 | `assets/audio/om/sent_6e704079.mp3` | Ilma adaadaa nan barbaada | I want my cousin | የአክስቴ ልጅን እፈልጋለሁ |
| 161 | `assets/audio/om/sent_3e83f7da.mp3` | Ilma eessumaa dhufe | My cousin came | የአጎቴ ልጅ መጣ |
| 162 | `assets/audio/om/sent_68466d64.mp3` | Ilma eessumaa eessa dha? | Where is my cousin? | የአጎቴ ልጅ የት ነው |
| 163 | `assets/audio/om/sent_fac02aad.mp3` | Ilma eessumaa nan jaalladha | I love my cousin | የአጎቴ ልጅን እወዳለሁ |
| 164 | `assets/audio/om/sent_450d1c26.mp3` | Ilma eessumaa nan barbaada | I want my cousin | የአጎቴ ልጅን እፈልጋለሁ |
| 165 | `assets/audio/om/sent_e234bbe2.mp3` | Paarkii bineensotaa eessa dha? | Where is the zoo? | የእንስሳት መካነ-አራዊት የት ነው |
| 166 | `assets/audio/om/sent_4328254c.mp3` | Quba miilaa na dhukkube | My toe hurts | የእግር ጣቴን አመመኝ |
| 167 | `assets/audio/om/sent_dde2e3ab.mp3` | Quba miilaa na dhukkube, qoricha nan barbaada | My toe hurts, I need medicine | የእግር ጣቴን አመመኝ መድሃኒት እፈልጋለሁ |
| 168 | `assets/audio/om/sent_80d36492.mp3` | Quba miilaa na dhukkube, maaloo na gargaari | My toe hurts, please help me | የእግር ጣቴን አመመኝ እባክህ እርዳኝ |
| 169 | `assets/audio/om/sent_29a3f477.mp3` | Ittoo kikii nyaachuu nan barbaada | I want to eat split pea stew | የክክ ወጥ መብላት እፈልጋለሁ |
| 170 | `assets/audio/om/sent_e384b8c1.mp3` | Ittoo kikii nyaadheera | I ate split pea stew | የክክ ወጥ በላሁ |
| 171 | `assets/audio/om/sent_d813e4ac.mp3` | Ittoo kikii nan barbaada | I want split pea stew | የክክ ወጥ እፈልጋለሁ |
| 172 | `assets/audio/om/sent_50a3f451.mp3` | Hiriyaa daree dhufe | My classmate came | የክፍል ጓደኛ መጣ |
| 173 | `assets/audio/om/sent_d20f7da1.mp3` | Hiriyaa daree eessa dha? | Where is my classmate? | የክፍል ጓደኛ የት ነው |
| 174 | `assets/audio/om/sent_4ebb343a.mp3` | Hiriyaa daree nan jaalladha | I love my classmate | የክፍል ጓደኛን እወዳለሁ |
| 175 | `assets/audio/om/sent_c402737f.mp3` | Hiriyaa daree nan barbaada | I want my classmate | የክፍል ጓደኛን እፈልጋለሁ |
| 176 | `assets/audio/om/sent_2c6d39d1.mp3` | Burushii ilkaanii argeera | I saw a toothbrush | የጥርስ ብሩሽ አየሁ |
| 177 | `assets/audio/om/sent_bb47c45b.mp3` | Burushii ilkaanii nan barbaada | I want a toothbrush | የጥርስ ብሩሽ እፈልጋለሁ |
| 178 | `assets/audio/om/sent_5e4d4d35.mp3` | Qoma na dhukkube | My chest hurts | ደረቴን አመመኝ |
| 179 | `assets/audio/om/sent_dad02a54.mp3` | Qoma na dhukkube, qoricha nan barbaada | My chest hurts, I need medicine | ደረቴን አመመኝ መድሃኒት እፈልጋለሁ |
| 180 | `assets/audio/om/sent_7b53aa9b.mp3` | Qoma na dhukkube, maaloo na gargaari | My chest hurts, please help me | ደረቴን አመመኝ እባክህ እርዳኝ |
| 181 | `assets/audio/om/sent_4f36789f.mp3` | Ani goota dha | I am brave | ደፋር ነኝ |
| 182 | `assets/audio/om/sent_512117b4.mp3` | Daabboo nyaachuu nan barbaada | I want to eat bread | ዳቦ መብላት እፈልጋለሁ |
| 183 | `assets/audio/om/sent_b6e3c5d6.mp3` | Daabboo nyaadheera | I ate bread | ዳቦ በላሁ |
| 184 | `assets/audio/om/sent_b49aada1.mp3` | Daakiyyee bareedaa dha | The duck is cute | ዳክዬ ቆንጆ ነው |
| 185 | `assets/audio/om/sent_ee4383b1.mp3` | Daakiyyee argeera | I saw a duck | ዳክዬ አየሁ |
| 186 | `assets/audio/om/sent_b66e33f6.mp3` | Daakiyyee nan jaalladha | I love ducks | ዳክዬ እወዳለሁ |
| 187 | `assets/audio/om/sent_2dd7f135.mp3` | Riqicha eessa dha? | Where is the bridge? | ድልድይ የት ነው |
| 188 | `assets/audio/om/sent_ec18a4e9.mp3` | Adurree bareedaa dha | The cat is cute | ድመት ቆንጆ ነው |
| 189 | `assets/audio/om/sent_7ac48249.mp3` | Adurree argeera | I saw a cat | ድመት አየሁ |
| 190 | `assets/audio/om/sent_5af797be.mp3` | Adurree nan jaalladha | I love cats | ድመት እወዳለሁ |
| 191 | `assets/audio/om/sent_12edde6d.mp3` | Dinnicha nyaachuu nan barbaada | I want to eat a potato | ድንች መብላት እፈልጋለሁ |
| 192 | `assets/audio/om/sent_866a6707.mp3` | Dinnicha nyaadheera | I ate a potato | ድንች በላሁ |
| 193 | `assets/audio/om/sent_f5400f42.mp3` | Dinnicha nan barbaada | I want a potato | ድንች እፈልጋለሁ |
| 194 | `assets/audio/om/sent_8a27d5cb.mp3` | Indaaqqoo bareedaa dha | The chicken is cute | ዶሮ ቆንጆ ነው |
| 195 | `assets/audio/om/sent_ba031f7b.mp3` | Indaaqqoo argeera | I saw a chicken | ዶሮ አየሁ |
| 196 | `assets/audio/om/sent_c8e67500.mp3` | Indaaqqoo nan jaalladha | I love chickens | ዶሮ እወዳለሁ |
| 197 | `assets/audio/om/sent_e38345d4.mp3` | Ittoo indaaqqoo nyaachuu nan barbaada | I want to eat doro wat | ዶሮ ወጥ መብላት እፈልጋለሁ |
| 198 | `assets/audio/om/sent_319001f6.mp3` | Ittoo indaaqqoo nyaadheera | I ate doro wat | ዶሮ ወጥ በላሁ |
| 199 | `assets/audio/om/sent_ef73b0b9.mp3` | Ittoo indaaqqoo nan barbaada | I want doro wat | ዶሮ ወጥ እፈልጋለሁ |
| 200 | `assets/audio/om/sent_847a72fe.mp3` | Doktara dhufe | The doctor came | ዶክተር መጣ |
| 201 | `assets/audio/om/sent_955442f8.mp3` | Doktara eessa dha? | Where is the doctor? | ዶክተር የት ነው |
| 202 | `assets/audio/om/sent_2a057279.mp3` | Doktara nan jaalladha | I love the doctor | ዶክተርን እወዳለሁ |
| 203 | `assets/audio/om/sent_21048972.mp3` | Doktara nan barbaada | I want the doctor | ዶክተርን እፈልጋለሁ |
| 204 | `assets/audio/om/sent_9d436654.mp3` | Dugda na dhukkube | My back hurts | ጀርባዬን አመመኝ |
| 205 | `assets/audio/om/sent_00fc8623.mp3` | Dugda na dhukkube, qoricha nan barbaada | My back hurts, I need medicine | ጀርባዬን አመመኝ መድሃኒት እፈልጋለሁ |
| 206 | `assets/audio/om/sent_606dd2ca.mp3` | Dugda na dhukkube, maaloo na gargaari | My back hurts, please help me | ጀርባዬን አመመኝ እባክህ እርዳኝ |
| 207 | `assets/audio/om/sent_3f457a86.mp3` | Jaakkeettii argeera | I saw a jacket | ጃኬት አየሁ |
| 208 | `assets/audio/om/sent_cb327bb6.mp3` | Jaakkeettii nan barbaada | I want a jacket | ጃኬት እፈልጋለሁ |
| 209 | `assets/audio/om/sent_390fa268.mp3` | Gurra na dhukkube | My ear hurts | ጆሮዬን አመመኝ |
| 210 | `assets/audio/om/sent_8d78ef7f.mp3` | Gurra na dhukkube, qoricha nan barbaada | My ear hurts, I need medicine | ጆሮዬን አመመኝ መድሃኒት እፈልጋለሁ |
| 211 | `assets/audio/om/sent_9ef407be.mp3` | Gurra na dhukkube, maaloo na gargaari | My ear hurts, please help me | ጆሮዬን አመመኝ እባክህ እርዳኝ |
| 212 | `assets/audio/om/sent_9107c324.mp3` | Qotee bulaa dhufe | The farmer came | ገበሬ መጣ |
| 213 | `assets/audio/om/sent_10b33e52.mp3` | Qotee bulaa eessa dha? | Where is the farmer? | ገበሬ የት ነው |
| 214 | `assets/audio/om/sent_58422927.mp3` | Qotee bulaa nan jaalladha | I love the farmer | ገበሬን እወዳለሁ |
| 215 | `assets/audio/om/sent_b12eff1c.mp3` | Qotee bulaa nan barbaada | I want the farmer | ገበሬን እፈልጋለሁ |
| 216 | `assets/audio/om/sent_7530b6f0.mp3` | Gabaa eessa dha? | Where is the market? | ገበያ የት ነው |
| 217 | `assets/audio/om/sent_14fb7e38.mp3` | Marqaa nyaachuu nan barbaada | I want to eat genfo | ገንፎ መብላት እፈልጋለሁ |
| 218 | `assets/audio/om/sent_31e3c10a.mp3` | Marqaa nyaadheera | I ate genfo | ገንፎ በላሁ |
| 219 | `assets/audio/om/sent_d117f8e5.mp3` | Marqaa nan barbaada | I want genfo | ገንፎ እፈልጋለሁ |
| 220 | `assets/audio/om/sent_59304194.mp3` | Jilba na dhukkube | My knee hurts | ጉልበቴን አመመኝ |
| 221 | `assets/audio/om/sent_96208b63.mp3` | Jilba na dhukkube, qoricha nan barbaada | My knee hurts, I need medicine | ጉልበቴን አመመኝ መድሃኒት እፈልጋለሁ |
| 222 | `assets/audio/om/sent_140a9a0a.mp3` | Jilba na dhukkube, maaloo na gargaari | My knee hurts, please help me | ጉልበቴን አመመኝ እባክህ እርዳኝ |
| 223 | `assets/audio/om/sent_9c5f383f.mp3` | Mixii bareedaa dha | The ant is cute | ጉንዳን ቆንጆ ነው |
| 224 | `assets/audio/om/sent_1a00a2df.mp3` | Mixii argeera | I saw an ant | ጉንዳን አየሁ |
| 225 | `assets/audio/om/sent_40bdb1ac.mp3` | Mixii nan jaalladha | I love ants | ጉንዳን እወዳለሁ |
| 226 | `assets/audio/om/sent_0458388b.mp3` | Gaala bareedaa dha | The camel is cute | ግመል ቆንጆ ነው |
| 227 | `assets/audio/om/sent_f6df3cbb.mp3` | Gaala argeera | I saw a camel | ግመል አየሁ |
| 228 | `assets/audio/om/sent_9c8ddc40.mp3` | Gaala nan jaalladha | I love camels | ግመል እወዳለሁ |
| 229 | `assets/audio/om/sent_1847fc53.mp3` | Raafuu nyaachuu nan barbaada | I want to eat gomen | ጎመን መብላት እፈልጋለሁ |
| 230 | `assets/audio/om/sent_0660440d.mp3` | Raafuu nyaadheera | I ate gomen | ጎመን በላሁ |
| 231 | `assets/audio/om/sent_10b483e0.mp3` | Raafuu nan barbaada | I want gomen | ጎመን እፈልጋለሁ |
| 232 | `assets/audio/om/sent_882fef2d.mp3` | Ollaa dhufe | My neighbor came | ጎረቤት መጣ |
| 233 | `assets/audio/om/sent_f63cda7d.mp3` | Ollaa eessa dha? | Where is my neighbor? | ጎረቤት የት ነው |
| 234 | `assets/audio/om/sent_67234fee.mp3` | Ollaa nan jaalladha | I love my neighbor | ጎረቤትን እወዳለሁ |
| 235 | `assets/audio/om/sent_cd880b33.mp3` | Ollaa nan barbaada | I want my neighbor | ጎረቤትን እፈልጋለሁ |
| 236 | `assets/audio/om/sent_0293845c.mp3` | Hiriyaa dhufe | My friend came | ጓደኛ መጣ |
| 237 | `assets/audio/om/sent_925ea6ea.mp3` | Hiriyaa eessa dha? | Where is my friend? | ጓደኛ የት ነው |
| 238 | `assets/audio/om/sent_ac8df08f.mp3` | Hiriyaa nan jaalladha | I love my friend | ጓደኛን እወዳለሁ |
| 239 | `assets/audio/om/sent_24229d04.mp3` | Hiriyaa nan barbaada | I want my friend | ጓደኛን እፈልጋለሁ |
| 240 | `assets/audio/om/sent_7c3367f7.mp3` | Dheebodheera, bishaan dhuguu nan barbaada | I am thirsty, I want to drink water | ጠማኝ ውሃ መጠጣት እፈልጋለሁ |
| 241 | `assets/audio/om/sent_2287a6ce.mp3` | Minjaala argeera | I saw a table | ጠረጴዛ አየሁ |
| 242 | `assets/audio/om/sent_4630bc4e.mp3` | Minjaala nan barbaada | I want a table | ጠረጴዛ እፈልጋለሁ |
| 243 | `assets/audio/om/sent_52368378.mp3` | Quba na dhukkube | My finger hurts | ጣቴን አመመኝ |
| 244 | `assets/audio/om/sent_653e94af.mp3` | Quba na dhukkube, qoricha nan barbaada | My finger hurts, I need medicine | ጣቴን አመመኝ መድሃኒት እፈልጋለሁ |
| 245 | `assets/audio/om/sent_97dfd24e.mp3` | Quba na dhukkube, maaloo na gargaari | My finger hurts, please help me | ጣቴን አመመኝ እባክህ እርዳኝ |
| 246 | `assets/audio/om/sent_753b45c5.mp3` | Ilkaan na dhukkube | My teeth hurt | ጥርሴን አመመኝ |
| 247 | `assets/audio/om/sent_b9210704.mp3` | Ilkaan na dhukkube, qoricha nan barbaada | My teeth hurt, I need medicine | ጥርሴን አመመኝ መድሃኒት እፈልጋለሁ |
| 248 | `assets/audio/om/sent_abc6c62b.mp3` | Ilkaan na dhukkube, maaloo na gargaari | My teeth hurt, please help me | ጥርሴን አመመኝ እባክህ እርዳኝ |
| 249 | `assets/audio/om/sent_36236556.mp3` | Waaddii nyaachuu nan barbaada | I want to eat tibs | ጥብስ መብላት እፈልጋለሁ |
| 250 | `assets/audio/om/sent_63041690.mp3` | Waaddii nyaadheera | I ate tibs | ጥብስ በላሁ |
| 251 | `assets/audio/om/sent_31ad0023.mp3` | Waaddii nan barbaada | I want tibs | ጥብስ እፈልጋለሁ |
| 252 | `assets/audio/om/sent_4893383a.mp3` | Illeettii bareedaa dha | The rabbit is cute | ጥንቸል ቆንጆ ነው |
| 253 | `assets/audio/om/sent_3c384dd0.mp3` | Illeettii argeera | I saw a rabbit | ጥንቸል አየሁ |
| 254 | `assets/audio/om/sent_70c150ff.mp3` | Illeettii nan jaalladha | I love rabbits | ጥንቸል እወዳለሁ |
| 255 | `assets/audio/om/sent_10f090dd.mp3` | Qamalee bareedaa dha | The monkey is cute | ጦጣ ቆንጆ ነው |
| 256 | `assets/audio/om/sent_f2ba037d.mp3` | Qamalee argeera | I saw a monkey | ጦጣ አየሁ |
| 257 | `assets/audio/om/sent_a3a8019a.mp3` | Qamalee nan jaalladha | I love monkeys | ጦጣ እወዳለሁ |
| 258 | `assets/audio/om/sent_9c021d44.mp3` | Kophee argeera | I saw shoes | ጫማ አየሁ |
| 259 | `assets/audio/om/sent_0ae7ba80.mp3` | Kophee nan barbaada | I want shoes | ጫማ እፈልጋለሁ |
| 260 | `assets/audio/om/sent_f54f20fd.mp3` | Cuunfaa dhuguu nan barbaada | I want to drink juice | ጭማቂ መጠጣት እፈልጋለሁ |
| 261 | `assets/audio/om/sent_61a76158.mp3` | Cuunfaa nan barbaada | I want juice | ጭማቂ እፈልጋለሁ |
| 262 | `assets/audio/om/sent_fbc17cb4.mp3` | Cuunfaa dhugeera | I drank juice | ጭማቂ ጠጣሁ |
| 263 | `assets/audio/om/sent_e02c62e4.mp3` | Rifeensa na dhukkube | My hair hurts | ፀጉር አመመኝ |
| 264 | `assets/audio/om/sent_e2823613.mp3` | Rifeensa na dhukkube, qoricha nan barbaada | My hair hurts, I need medicine | ፀጉር አመመኝ መድሃኒት እፈልጋለሁ |
| 265 | `assets/audio/om/sent_612e23da.mp3` | Rifeensa na dhukkube, maaloo na gargaari | My hair hurts, please help me | ፀጉር አመመኝ እባክህ እርዳኝ |
| 266 | `assets/audio/om/sent_79ef45e5.mp3` | Farda bareedaa dha | The horse is cute | ፈረስ ቆንጆ ነው |
| 267 | `assets/audio/om/sent_180078f5.mp3` | Farda argeera | I saw a horse | ፈረስ አየሁ |
| 268 | `assets/audio/om/sent_c61c74e2.mp3` | Farda nan jaalladha | I love horses | ፈረስ እወዳለሁ |
| 269 | `assets/audio/om/sent_3639adb5.mp3` | Sodaadheera, maaloo na gargaari | I am scared, please help me | ፈራሁኝ እባክህ እርዳኝ |
| 270 | `assets/audio/om/sent_7d2b36e2.mp3` | Fuula na dhukkube | My face hurts | ፊቴን አመመኝ |
| 271 | `assets/audio/om/sent_cc82179d.mp3` | Fuula na dhukkube, qoricha nan barbaada | My face hurts, I need medicine | ፊቴን አመመኝ መድሃኒት እፈልጋለሁ |
| 272 | `assets/audio/om/sent_be9c824c.mp3` | Fuula na dhukkube, maaloo na gargaari | My face hurts, please help me | ፊቴን አመመኝ እባክህ እርዳኝ |
| 273 | `assets/audio/om/sent_98767d00.mp3` | Fiinyaa argeera | I saw a balloon | ፊኛ አየሁ |
| 274 | `assets/audio/om/sent_d5fa4684.mp3` | Fiinyaa nan barbaada | I want a balloon | ፊኛ እፈልጋለሁ |
| 275 | `assets/audio/om/sent_7ef8f5b5.mp3` | Faashaa nan barbaada | I need a bandage | ፋሻ እፈልጋለሁ |
| 276 | `assets/audio/om/sent_c5d2935f.mp3` | Firfirii nyaachuu nan barbaada | I want to eat firfir | ፍርፍር መብላት እፈልጋለሁ |
| 277 | `assets/audio/om/sent_9702cb29.mp3` | Firfirii nyaadheera | I ate firfir | ፍርፍር በላሁ |
| 278 | `assets/audio/om/sent_29917dc4.mp3` | Firfirii nan barbaada | I want firfir | ፍርፍር እፈልጋለሁ |
| 279 | `assets/audio/om/sent_b11819bb.mp3` | Re'ee bareedaa dha | The goat is cute | ፍየል ቆንጆ ነው |
| 280 | `assets/audio/om/sent_fc7ab54b.mp3` | Re'ee argeera | I saw a goat | ፍየል አየሁ |
| 281 | `assets/audio/om/sent_3a4aa5f0.mp3` | Re'ee nan jaalladha | I love goats | ፍየል እወዳለሁ |
| 282 | `assets/audio/om/sent_5b7d1f86.mp3` | Fooxaa argeera | I saw a towel | ፎጣ አየሁ |
| 283 | `assets/audio/om/sent_b7c41ab6.mp3` | Fooxaa nan barbaada | I want a towel | ፎጣ እፈልጋለሁ |
| 284 | `assets/audio/om/sent_23f6cdaa.mp3` | Piizaa nyaachuu nan barbaada | I want to eat pizza | ፒዛ መብላት እፈልጋለሁ |
| 285 | `assets/audio/om/sent_1e248474.mp3` | Piizaa nyaadheera | I ate pizza | ፒዛ በላሁ |
| 286 | `assets/audio/om/sent_5ebcffbf.mp3` | Piizaa nan barbaada | I want pizza | ፒዛ እፈልጋለሁ |
| 287 | `assets/audio/om/sent_814ded49.mp3` | Paastaa nyaachuu nan barbaada | I want to eat pasta | ፓስታ መብላት እፈልጋለሁ |
| 288 | `assets/audio/om/sent_955ba473.mp3` | Paastaa nyaadheera | I ate pasta | ፓስታ በላሁ |
| 289 | `assets/audio/om/sent_c7e2d556.mp3` | Paastaa nan barbaada | I want pasta | ፓስታ እፈልጋለሁ |
| 290 | `assets/audio/om/sent_fe7380a2.mp3` | Paappayaa nyaachuu nan barbaada | I want to eat a papaya | ፓፓያ መብላት እፈልጋለሁ |
| 291 | `assets/audio/om/sent_163cfa0c.mp3` | Paappayaa nyaadheera | I ate a papaya | ፓፓያ በላሁ |
| 292 | `assets/audio/om/sent_07119207.mp3` | Paappayaa nan barbaada | I want a papaya | ፓፓያ እፈልጋለሁ |
| 293 | `assets/audio/om/sent_51427eaf.mp3` | Poolisii dhufe | The police officer came | ፖሊስ መጣ |
| 294 | `assets/audio/om/sent_8350f6ab.mp3` | Poolisii eessa dha? | Where is the police officer? | ፖሊስ የት ነው |
| 295 | `assets/audio/om/sent_95868280.mp3` | Poolisii nan jaalladha | I love the police officer | ፖሊስን እወዳለሁ |
| 296 | `assets/audio/om/sent_7e37c121.mp3` | Poolisii nan barbaada | I want the police officer | ፖሊስን እፈልጋለሁ |
| 297 | `assets/audio/om/sent_9283cc9b.mp3` | Appilii nyaachuu nan barbaada | I want to eat an apple | ፖም መብላት እፈልጋለሁ |
| 298 | `assets/audio/om/sent_9612e695.mp3` | Appilii nyaadheera | I ate an apple | ፖም በላሁ |
| 299 | `assets/audio/om/sent_97de93d8.mp3` | Appilii nan barbaada | I want an apple | ፖም እፈልጋለሁ |
| 300 | `assets/audio/om/sent_a2c053d4.mp3` | Mana poostaa eessa dha? | Where is the post office? | ፖስታ ቤት የት ነው |

### Unindexed Amharic-Only `sent_*.mp3` Files (28 files)

These `sent_*.mp3` files exist in `assets/audio/am/` without an entry in `kBundledSentenceAudio` / `kBundledSentenceOm` (no Oromo translation invented):

`assets/audio/am/sent_0bea55d3.mp3`, `assets/audio/am/sent_0d89a5ad.mp3`, `assets/audio/am/sent_12f4c650.mp3`, `assets/audio/am/sent_18485e44.mp3`, `assets/audio/am/sent_1ce6a67c.mp3`, `assets/audio/am/sent_214d0ecd.mp3`, `assets/audio/am/sent_36a5b693.mp3`, `assets/audio/am/sent_3b979f80.mp3`, `assets/audio/am/sent_3be3b5f3.mp3`, `assets/audio/am/sent_42744775.mp3`, `assets/audio/am/sent_43c24d01.mp3`, `assets/audio/am/sent_465d88de.mp3`, `assets/audio/am/sent_505c02a1.mp3`, `assets/audio/am/sent_6387145e.mp3`, `assets/audio/am/sent_83b4951c.mp3`, `assets/audio/am/sent_98e61597.mp3`, `assets/audio/am/sent_a285da2e.mp3`, `assets/audio/am/sent_b20b88ea.mp3`, `assets/audio/am/sent_b3a1359d.mp3`, `assets/audio/am/sent_c2273cd1.mp3`, `assets/audio/am/sent_c25ac884.mp3`, `assets/audio/am/sent_d0e5dabc.mp3`, `assets/audio/am/sent_d91a3be9.mp3`, `assets/audio/am/sent_de5badc8.mp3`, `assets/audio/am/sent_e3b2d80a.mp3`, `assets/audio/am/sent_ea270905.mp3`, `assets/audio/am/sent_f026df01.mp3`, `assets/audio/am/sent_f149524c.mp3`
