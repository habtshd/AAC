# -*- coding: utf-8 -*-
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED_PATH = ROOT / 'assets' / 'seed' / 'vocabulary.json'
BUNDLED_AM_PATH = ROOT / 'lib' / 'services' / 'bundled_sentences.dart'
BUNDLED_I18N_PATH = ROOT / 'lib' / 'services' / 'bundled_sentences_i18n.dart'
SCRATCH_DIR = ROOT / 'tool' / '_tmp_audio_build'
SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

VOWELS_IPA = ['ɛ', 'uː', 'iː', 'ɑː', 'eː', 'ɪ', 'oː']

# Ethiopic base codepoints (order-0) -> IPA consonant
FIDEL_BASES = {
    0x1200: 'h',   # ሀ
    0x1208: 'l',   # ለ
    0x1210: 'h',   # ሐ
    0x1218: 'm',   # መ
    0x1220: 's',   # ሠ
    0x1228: 'ɾ',   # ረ
    0x1230: 's',   # ሰ
    0x1238: 'ʃ',   # ሸ
    0x1240: 'k',   # ቀ
    0x1248: 'kw',  # ቈ (offset 0,2,3,4,5)
    0x1250: 'k',   # ቐ
    0x1260: 'b',   # በ
    0x1268: 'v',   # ቨ
    0x1270: 't',   # ተ
    0x1278: 'tʃ',  # ቸ
    0x1280: 'h',   # ኀ
    0x1290: 'n',   # ነ
    0x1298: 'nj',  # ኘ
    0x12A0: '',    # አ
    0x12A8: 'k',   # ከ
    0x12B0: 'kw',  # ኰ
    0x12B8: 'h',   # ኸ
    0x12C8: 'w',   # ወ
    0x12D0: '',    # ዐ
    0x12D8: 'z',   # ዘ
    0x12E0: 'ʒ',   # ዠ
    0x12E8: 'j',   # የ
    0x12F0: 'd',   # ደ
    0x1300: 'dʒ',  # ጀ
    0x1308: 'ɡ',   # ገ
    0x1310: 'ɡw',  # ጐ
    0x1320: 't',   # ጠ
    0x1328: 'tʃ',  # ጨ
    0x1330: 'p',   # ጰ
    0x1338: 'ts',  # ጸ
    0x1340: 'ts',  # ፀ
    0x1348: 'f',   # ፈ
    0x1350: 'p',   # ፐ
}

# Common -wa (labialized 8th order) characters at base+7
FIDEL_WA = {
    0x1207: 'hwɑː', 0x120F: 'lwɑː', 0x1217: 'hwɑː', 0x121F: 'mwɑː',
    0x1227: 'swɑː', 0x122F: 'ɾwɑː', 0x1237: 'swɑː', 0x123F: 'ʃwɑː',
    0x1247: 'kwɑː', 0x1267: 'bwɑː', 0x1277: 'twɑː', 0x127F: 'tʃwɑː',
    0x1297: 'nwɑː', 0x129F: 'njwɑː', 0x12AF: 'kwɑː', 0x12DF: 'zwɑː',
    0x12F7: 'dwɑː', 0x1307: 'dʒwɑː', 0x130F: 'ɡwɑː', 0x1327: 'twɑː',
    0x132F: 'tʃwɑː', 0x133F: 'tswɑː', 0x1347: 'tswɑː', 0x134F: 'fwɑː',
}

OROMO_DIGRAPHS = [
    ('ch', 'tʃ'), ('sh', 'ʃ'), ('ny', 'nj'), ('dh', 'd'), ('ph', 'p'),
    ('ts', 'ts'), ('zh', 'ʒ'),
    ('aa', 'ɑː'), ('ee', 'eː'), ('ii', 'iː'), ('oo', 'oː'), ('uu', 'uː'),
]

OROMO_CHARS = {
    'a': 'ʌ', 'e': 'ɛ', 'i': 'ɪ', 'o': 'ɔ', 'u': 'ʊ',
    'b': 'b', 'c': 'tʃ', 'd': 'd', 'f': 'f', 'g': 'ɡ', 'h': 'h',
    'j': 'dʒ', 'k': 'k', 'l': 'l', 'm': 'm', 'n': 'n', 'p': 'p',
    'q': 'k', 'r': 'ɾ', 's': 's', 't': 't', 'v': 'v', 'w': 'w',
    'x': 't', 'y': 'j', 'z': 'z', "'": '',
}


def clean_spoken_text(text: str) -> str:
    s = re.sub(r'\s*\([^)]*\)', '', text)
    s = s.split('/')[0].strip()
    return s


def oromo_word_to_ipa(word: str) -> str:
    w = word.lower().strip(".,!?;:\"“”")
    if not w:
        return ''
    # Collapse double consonants (e.g. dd -> d) while preserving double vowels
    out = []
    i = 0
    prev_cons = None
    while i < len(w):
        matched = False
        for dg, ipa in OROMO_DIGRAPHS:
            if w.startswith(dg, i):
                is_vowel = dg[0] in 'aeiou'
                if is_vowel:
                    out.append(ipa)
                    prev_cons = None
                else:
                    if prev_cons != ipa:
                        out.append(ipa)
                    prev_cons = ipa
                i += len(dg)
                matched = True
                break
        if matched:
            continue
        ch = w[i]
        ipa = OROMO_CHARS.get(ch, '')
        if ch in 'aeiou':
            if ipa:
                out.append(ipa)
            prev_cons = None
        elif ipa:
            if prev_cons != ipa:
                out.append(ipa)
            prev_cons = ipa
        i += 1
    return ''.join(out)


def tigrigna_word_to_ipa(word: str) -> str:
    w = word.strip(".,!?;:\"“”፣።")
    if not w:
        return ''
    syllables = []
    chars = list(w)
    for idx, ch in enumerate(chars):
        cp = ord(ch)
        if cp in FIDEL_WA:
            syllables.append(FIDEL_WA[cp])
            continue
        base = cp - (cp % 8)
        order = cp % 8
        if base not in FIDEL_BASES or order >= 7:
            continue
        cons = FIDEL_BASES[base]
        # In Tigrigna 1st-order ሀ/ሐ/ኀ/አ/ዐ are pronounced 'a' (ɑː) in many stems
        if order == 0 and base in (0x1200, 0x1210, 0x1280, 0x12A0, 0x12D0):
            vowel = 'ɑː'
        elif order == 5:
            # 6th order (sads) is vowelless at word end or when simple coda
            if idx == len(chars) - 1:
                vowel = ''
            else:
                vowel = 'ɪ'
        else:
            vowel = VOWELS_IPA[order]
        syllables.append(cons + vowel)
    return '.'.join(s for s in syllables if s)


def sentence_to_ipa_list(text: str, lang: str) -> list[str]:
    cleaned = clean_spoken_text(text)
    parts = re.split(r'[\s,፣።]+', cleaned)
    res = []
    for p in parts:
        p = p.strip()
        if not p:
            continue
        ipa = oromo_word_to_ipa(p) if lang == 'om' else tigrigna_word_to_ipa(p)
        if ipa:
            res.append(ipa)
    return res


def main():
    seed = json.loads(SEED_PATH.read_text(encoding='utf-8'))
    items_om = {}
    items_ti = {}

    for cat in seed['categories']:
        for it in cat['items']:
            slug = it['slug']
            if slug not in items_om and it.get('om'):
                items_om[slug] = it['om']
            if slug not in items_ti and it.get('ti'):
                items_ti[slug] = it['ti']
            for idx, rel in enumerate(it.get('related', [])):
                rslug = f'{slug}_rel_{idx}'
                if rslug not in items_om and rel.get('om'):
                    items_om[rslug] = rel['om']
                if rslug not in items_ti and rel.get('ti'):
                    items_ti[rslug] = rel['ti']

    extra_om = {
        'resp_yes': 'Eeyyee',
        'resp_no': 'Lakki',
        'resp_is': 'Dha',
        'resp_is_not': 'Miti',
        'resp_ok': 'Tole',
        'resp_why': 'Maaliif',
        'pain_shortcut': 'Na dhukkube',
        'help_me': 'Na gargaaraa',
    }
    extra_ti = {
        'resp_yes': 'እወ',
        'resp_no': 'ኣይፋል',
        'resp_is': 'እዩ',
        'resp_is_not': 'ኣይኮነን',
        'resp_ok': 'ሕራይ',
        'resp_why': 'ስለምንታይ',
        'pain_shortcut': 'ኣሕሚሙኒ',
        'help_me': 'ሓግዙኒ',
    }
    for k, v in extra_om.items():
        items_om.setdefault(k, v)
    for k, v in extra_ti.items():
        items_ti.setdefault(k, v)

    # Sentences
    bundled_am = BUNDLED_AM_PATH.read_text(encoding='utf-8')
    am_to_id = {
        m.group(1).replace("\\'", "'"): m.group(2)
        for m in re.finditer(r"  '([^']+)': 'audio/am/(sent_[0-9a-f]+)\.mp3',", bundled_am)
    }

    i18n_text = BUNDLED_I18N_PATH.read_text(encoding='utf-8')
    om_block = i18n_text.split('const Map<String, String> kBundledSentenceTi')[0]
    ti_block = i18n_text.split('const Map<String, String> kBundledSentenceTi')[1]

    for m in re.finditer(r"  '((?:\\'|[^'])*)': '((?:\\'|[^'])*)',", om_block):
        am = m.group(1).replace("\\'", "'")
        om = m.group(2).replace("\\'", "'")
        if am in am_to_id:
            items_om[am_to_id[am]] = om

    for m in re.finditer(r"  '((?:\\'|[^'])*)': '((?:\\'|[^'])*)',", ti_block):
        am = m.group(1).replace("\\'", "'")
        ti = m.group(2).replace("\\'", "'")
        if am in am_to_id:
            items_ti[am_to_id[am]] = ti

    jobs = []
    for lang, mapping in [('om', items_om), ('ti', items_ti)]:
        out_dir = ROOT / 'assets' / 'audio' / lang
        out_dir.mkdir(parents=True, exist_ok=True)
        for slug, text in mapping.items():
            ipa_words = sentence_to_ipa_list(text, lang)
            if not ipa_words:
                continue
            out_path = str(out_dir / f'{slug}.wav')
            jobs.append({
                'lang': lang,
                'slug': slug,
                'text': clean_spoken_text(text),
                'ipa_words': ipa_words,
                'out': out_path,
            })

    manifest_path = SCRATCH_DIR / 'jobs.json'
    manifest_path.write_text(json.dumps(jobs, ensure_ascii=False), encoding='utf-8')
    print(f'Prepared {len(jobs)} audio synthesis jobs ({len(items_om)} om + {len(items_ti)} ti).')

    ps1_path = SCRATCH_DIR / 'synth_batch.ps1'
    ps1_path.write_text(r'''
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech

$jobsPath = $args[0]
$jobs = Get-Content -Raw -Encoding UTF8 $jobsPath | ConvertFrom-Json

$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
try {
    $voices = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'en-*' }
    $zira = $voices | Where-Object { $_.VoiceInfo.Name -like '*Zira*' } | Select-Object -First 1
    if ($zira) { $synth.SelectVoice($zira.VoiceInfo.Name) }
    elseif ($voices.Count -gt 0) { $synth.SelectVoice($voices[0].VoiceInfo.Name) }
    $synth.Rate = -1
    $synth.Volume = 100

    $format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
        11025,
        [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
        [System.Speech.AudioFormat.AudioChannel]::Mono
    )

    $done = 0
    $skipped = 0
    $fallback = 0
    foreach ($j in $jobs) {
        $out = $j.out
        if ((Test-Path $out) -and ((Get-Item $out).Length -gt 100)) {
            $skipped++
            continue
        }
        $phElements = ($j.ipa_words | ForEach-Object {
            $esc = [System.Security.SecurityElement]::Escape($_)
            "<phoneme alphabet='ipa' ph='$esc'>word</phoneme>"
        }) -join ' '
        $ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>$phElements</speak>"

        $synth.SetOutputToWaveFile($out, $format)
        try {
            $synth.SpeakSsml($ssml)
        } catch {
            $fallback++
            $synth.Speak([string]$j.text)
        }
        $synth.SetOutputToNull()
        $done++
    }
    Write-Host "Batch complete: synthesized=$done, skipped=$skipped, fallback=$fallback"
} finally {
    $synth.Dispose()
}
''', encoding='utf-8')

    subprocess.run(
        ['powershell', '-ExecutionPolicy', 'Bypass', '-File', str(ps1_path), str(manifest_path)],
        check=True,
    )

if __name__ == '__main__':
    main()
