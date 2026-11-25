# -*- coding: utf-8 -*-
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED_PATH = ROOT / 'assets' / 'seed' / 'vocabulary.json'
BUNDLED_PATH = ROOT / 'lib' / 'services' / 'bundled_sentences.dart'
OUT_DART_PATH = ROOT / 'lib' / 'services' / 'bundled_sentences_i18n.dart'

DRINK_SLUGS = {'water', 'milk', 'tea', 'juice', 'coffee', 'soda', 'tej', 'tella'}
FEM_PEOPLE = {'እናቴ', 'እህቴ', 'አክስቴ', 'ቤት አያቴ', 'ሴት ልጅ'}
BODY_ACC = {
    'ራስ': 'ራሴን', 'ሆድ': 'ሆዴን', 'ጥርስ': 'ጥርሴን', 'እጅ': 'እጄን', 'እግር': 'እግሬን',
    'አፍ': 'አፌን', 'አፍንጫ': 'አፍንጫዬን', 'ዐይን': 'ዐይኔን', 'ጆሮ': 'ጆሮዬን',
    'ክንድ': 'ክንዴን', 'ጣት': 'ጣቴን', 'ጉልበት': 'ጉልበቴን', 'ጀርባ': 'ጀርባዬን',
    'ደረት': 'ደረቴን', 'አንገት': 'አንገቴን', 'ፊት': 'ፊቴን', 'ትከሻ': 'ትከሻዬን',
    'የእግር ጣት': 'የእግር ጣቴን', 'ምላስ': 'ምላሴን', 'ክርን': 'ክርኔን',
}

def norm(s: str) -> str:
    return re.sub(r'\s+', ' ', s.replace('?', '').replace('!', '')).strip()

am_to_om = {
    'ውሃ እፈልጋለሁ': 'Bishaan nan barbaada',
    'እንጀራ መብላት እፈልጋለሁ': 'Buddeena nyaachuu nan barbaada',
    'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ': 'Mana qulqullinaa deemuu nan barbaada',
    'እባክህ እርዳኝ': 'Maaloo na gargaari',
    'ደህና ነኝ አመሰግናለሁ': 'Nagaa koo dha, galatoomi',
    'ውሃ እና እንጀራ እፈልጋለሁ': 'Bishaan fi buddeena nan barbaada',
    'የት ነው': 'Eessa jira?',
    'የት እንሂድ': 'Eessa haa deemnu?',
    'መጸዳጃ ቤት የት ነው': 'Mana qulqullinaa eessa jira?',
    'ቤት የት ነው': 'Manni eessa jira?',
    'ምን ነው': 'Maal inni?',
    'ምን አለ': 'Maaltu jira?',
    'ምን ተፈጠረ': 'Maaltu uumame?',
    'መቼ ነው': 'Yoom inni?',
    'መቼ እንሄዳለን': 'Yoom deemna?',
    'ማን ነው': 'Eenyu inni?',
    'ማን መጣ': 'Eenyutu dhufe?',
    'ለምን አይሆንም': 'Maaliif hin ta\'u?',
    'ለምን ነው': 'Maaliif inni?',
    'እንዴት ነህ': 'Akkam jirta?',
    'እንዴት ነሽ': 'Akkam jirta?',
    'እንዴት ነው': 'Akkam inni?',
    'ሰላም ደህና ነህ': 'Nagaa, akkam jirta?',
    'ሰላም እንደምን ነህ': 'Nagaa, akkam jirta?',
    'በጣም አመሰግናለሁ': 'Baay\'ee galatoomi',
    'አመሰግናለሁ ደህና ሁን': 'Galatoomi, nagaan turi',
    'ራበኝ እንጀራ መብላት እፈልጋለሁ': 'Beela\'eera, buddeena nyaachuu nan barbaada',
    'ራበኝ ምሳ እፈልጋለሁ': 'Beela\'eera, laaqana nan barbaada',
    'ጠማኝ ውሃ እፈልጋለሁ': 'Dheebodheera, bishaan nan barbaada',
    'ጠማኝ ውሃ መጠጣት እፈልጋለሁ': 'Dheebodheera, bishaan dhuguu nan barbaada',
    'ደከመኝ መተኛት እፈልጋለሁ': 'Dadhabbeera, rafuu nan barbaada',
    'እንቅልፌ መጣ መተኛት እፈልጋለሁ': 'Hirribni na qabe, rafuu nan barbaada',
    'ፈራሁኝ እባክህ እርዳኝ': 'Sodaadheera, maaloo na gargaari',
    'ተጨነኩ እባክህ እርዳኝ': 'Yaadda\'eera, maaloo na gargaari',
    'ህመም አለኝ': 'Dhukkubbii qaba',
    'ህመም አለኝ እባክህ እርዳኝ': 'Dhukkubbii qaba, maaloo na gargaari',
    'መርፌ አልፈልግም': 'Lilmoo hin barbaadu',
    'መርፌ እፈራለሁ': 'Lilmoo nan sodaadha',
    'ሙቀት ተሰማኝ እባክህ እርዳኝ': 'Na ho\'eera, maaloo na gargaari',
    'ብርድ ተሰማኝ እባክህ እርዳኝ': 'Na qorreera, maaloo na gargaari',
    'ትኩሳት አለኝ': 'Ho\'a qaamaa qaba',
    'ትኩሳት አለኝ እባክህ እርዳኝ': 'Ho\'a qaamaa qaba, maaloo na gargaari',
    'አመመኝ እባክህ እርዳኝ': 'Na dhukkubeera, maaloo na gargaari',
    'እባክህ ፋሻ ስጠኝ': 'Maaloo faashaa naaf kenni',
    'ፋሻ እፈልጋለሁ': 'Faashaa nan barbaada',
}

am_to_ti = {
    'ውሃ እፈልጋለሁ': 'ማይ ይደሊ',
    'እንጀራ መብላት እፈልጋለሁ': 'እንጀራ ክበልዕ ይደሊ',
    'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ': 'ናብ መጸዳጃ ቤት ክኸይድ ይደሊ',
    'እባክህ እርዳኝ': 'በጃኻ ሓግዘኒ',
    'ደህና ነኝ አመሰግናለሁ': 'ደሓን እየ፣ የቐንየለይ',
    'ውሃ እና እንጀራ እፈልጋለሁ': 'ማይን እንጀራን ይደሊ',
    'የት ነው': 'ኣበይ እዩ?',
    'የት እንሂድ': 'ናበይ ንኺድ?',
    'መጸዳጃ ቤት የት ነው': 'መጸዳጃ ቤት ኣበይ እዩ?',
    'ቤት የት ነው': 'ገዛ ኣበይ እዩ?',
    'ምን ነው': 'ምንታይ እዩ?',
    'ምን አለ': 'ምንታይ ኣሎ?',
    'ምን ተፈጠረ': 'ምንታይ ተፈጢሩ?',
    'መቼ ነው': 'መዓስ እዩ?',
    'መቼ እንሄዳለን': 'መዓስ ንኸይድ?',
    'ማን ነው': 'መን እዩ?',
    'ማን መጣ': 'መን መጺኡ?',
    'ለምን አይሆንም': 'ስለምንታይ ዘይከውን?',
    'ለምን ነው': 'ስለምንታይ እዩ?',
    'እንዴት ነህ': 'ከመይ ኣለኻ?',
    'እንዴት ነሽ': 'ከመይ ኣለኺ?',
    'እንዴት ነው': 'ከመይ እዩ?',
    'ሰላም ደህና ነህ': 'ሰላም፣ ደሓን ዲኻ?',
    'ሰላም እንደምን ነህ': 'ሰላም፣ ከመይ ኣለኻ?',
    'በጣም አመሰግናለሁ': 'ብጣዕሚ የቐንየለይ',
    'አመሰግናለሁ ደህና ሁን': 'የቐንየለይ፣ ደሓን ኩን',
    'ራበኝ እንጀራ መብላት እፈልጋለሁ': 'ጠምዩኒ፣ እንጀራ ክበልዕ ይደሊ',
    'ራበኝ ምሳ እፈልጋለሁ': 'ጠምዩኒ፣ ምሳሕ ይደሊ',
    'ጠማኝ ውሃ እፈልጋለሁ': 'ጸሚኡኒ፣ ማይ ይደሊ',
    'ጠማኝ ውሃ መጠጣት እፈልጋለሁ': 'ጸሚኡኒ፣ ማይ ክሰቲ ይደሊ',
    'ደከመኝ መተኛት እፈልጋለሁ': 'ደኺመ፣ ክድቅስ ይደሊ',
    'እንቅልፌ መጣ መተኛት እፈልጋለሁ': 'ድቃስ መጺኡኒ፣ ክድቅስ ይደሊ',
    'ፈራሁኝ እባክህ እርዳኝ': 'ፈሪሐ፣ በጃኻ ሓግዘኒ',
    'ተጨነኩ እባክህ እርዳኝ': 'ተጨኒቐ፣ በጃኻ ሓግዘኒ',
    'ህመም አለኝ': 'ቃንዛ ኣለኒ',
    'ህመም አለኝ እባክህ እርዳኝ': 'ቃንዛ ኣለኒ፣ በጃኻ ሓግዘኒ',
    'መርፌ አልፈልግም': 'መርፍእ ኣይደልን',
    'መርፌ እፈራለሁ': 'መርፍእ ይፈርሕ',
    'ሙቀት ተሰማኝ እባክህ እርዳኝ': 'ረሲኑኒ፣ በጃኻ ሓግዘኒ',
    'ብርድ ተሰማኝ እባክህ እርዳኝ': 'ቆሪሩኒ፣ በጃኻ ሓግዘኒ',
    'ትኩሳት አለኝ': 'ረስኒ ኣለኒ',
    'ትኩሳት አለኝ እባክህ እርዳኝ': 'ረስኒ ኣለኒ፣ በጃኻ ሓግዘኒ',
    'አመመኝ እባክህ እርዳኝ': 'ኣሕሚሙኒ፣ በጃኻ ሓግዘኒ',
    'እባክህ ፋሻ ስጠኝ': 'በጃኻ ፋሻ ሃበኒ',
    'ፋሻ እፈልጋለሁ': 'ፋሻ ይደሊ',
}

# Verbal noun stems in Tigrigna for actions category (ከ...)
TI_CONJ_INF = {
    'play': 'ክጻወት', 'run': 'ክጎዪ', 'walk': 'ክኸይድ', 'wash': 'ክሕጸብ',
    'read': 'ከንብብ', 'write': 'ክጽሕፍ', 'listen': 'ክሰምዕ', 'draw': 'ክስእል',
    'jump': 'ክዘልል', 'sit': 'ኮፍ ክብል', 'stand': 'ጠጠው ክብል', 'sing': 'ክዝምር',
    'dance': 'ክስዕስዕ', 'cook': 'ከብስል', 'clean': 'ከጽሪ', 'wait_action': 'ክጽበ',
    'eat_action': 'ክበልዕ', 'drink_action': 'ክሰቲ', 'help_action': 'ክሕግዝ',
    'look_action': 'ክርኢ', 'give_action': 'ክህብ', 'take_action': 'ክወስድ',
    'open_action': 'ክኸፍት', 'close_action': 'ክዓጹ', 'swim': 'ክሕምብስ',
    'climb': 'ክድይብ', 'push': 'ክደፍእ',
}

data = json.loads(SEED_PATH.read_text(encoding='utf-8'))

for cat in data['categories']:
    cs = cat['slug']
    for it in cat['items']:
        slug = it['slug']
        am = it['am'].strip()
        om = it['om'].strip()
        ti = it['ti'].strip()
        wt = it.get('word_type', '')

        om_l = om[0].lower() + om[1:] if om else om

        if wt == 'food':
            am_to_om[norm(f'{am} እፈልጋለሁ')] = f'{om} nan barbaada'
            am_to_ti[norm(f'{am} እፈልጋለሁ')] = f'{ti} ይደሊ'
            if slug in DRINK_SLUGS:
                am_to_om[norm(f'{am} መጠጣት እፈልጋለሁ')] = f'{om} dhuguu nan barbaada'
                am_to_om[norm(f'{am} ጠጣሁ')] = f'{om} dhugeera'
                am_to_ti[norm(f'{am} መጠጣት እፈልጋለሁ')] = f'{ti} ክሰቲ ይደሊ'
                am_to_ti[norm(f'{am} ጠጣሁ')] = f'{ti} ሰትየ'
            else:
                am_to_om[norm(f'{am} መብላት እፈልጋለሁ')] = f'{om} nyaachuu nan barbaada'
                am_to_om[norm(f'{am} በላሁ')] = f'{om} nyaadheera'
                am_to_ti[norm(f'{am} መብላት እፈልጋለሁ')] = f'{ti} ክበልዕ ይደሊ'
                am_to_ti[norm(f'{am} በላሁ')] = f'{ti} በሊዐ'
            am_to_om[norm(f'እባክህ {am} ስጠኝ')] = f'Maaloo {om_l} naaf kenni'
            am_to_ti[norm(f'እባክህ {am} ስጠኝ')] = f'በጃኻ {ti} ሃበኒ'

        elif wt == 'place':
            am_to_om[norm(f'ወደ {am} መሄድ እፈልጋለሁ')] = f'{om} deemuu nan barbaada'
            am_to_om[norm(f'ወደ {am} ሄድኩኝ')] = f'{om} deemeera'
            am_to_om[norm(f'ወደ {am} እንሂድ')] = f'Kottaa gara {om_l} deemna'
            am_to_om[norm(f'{am} የት ነው')] = f'{om} eessa jira?'

            am_to_ti[norm(f'ወደ {am} መሄድ እፈልጋለሁ')] = f'ናብ {ti} ክኸይድ ይደሊ'
            am_to_ti[norm(f'ወደ {am} ሄድኩኝ')] = f'ናብ {ti} ከይደ'
            am_to_ti[norm(f'ወደ {am} እንሂድ')] = f'ናብ {ti} ንኺድ'
            am_to_ti[norm(f'{am} የት ነው')] = f'{ti} ኣበይ እዩ?'

        elif wt == 'body':
            acc = BODY_ACC.get(am, am)
            am_to_om[norm(f'{acc} አመመኝ')] = f'{om} koo na dhukkube'
            am_to_om[norm(f'{acc} አመመኝ መድሃኒት እፈልጋለሁ')] = f'{om} koo na dhukkube, qoricha nan barbaada'
            am_to_om[norm(f'{acc} አመመኝ እባክህ እርዳኝ')] = f'{om} koo na dhukkube, maaloo na gargaari'

            am_to_ti[norm(f'{acc} አመመኝ')] = f'{ti}ይ ኣሕሚሙኒ'
            am_to_ti[norm(f'{acc} አመመኝ መድሃኒት እፈልጋለሁ')] = f'{ti}ይ ኣሕሚሙኒ፣ መድሃኒት ይደሊ'
            am_to_ti[norm(f'{acc} አመመኝ እባክህ እርዳኝ')] = f'{ti}ይ ኣሕሚሙኒ፣ በጃኻ ሓግዘኒ'

        elif wt == 'feeling':
            if slug in ('bandage', 'fever', 'pain', 'injection'):
                pass
            elif slug in ('brave', 'lonely'):
                am_to_om[norm(f'{am} ነኝ')] = f'Ani {om_l} dha'
                am_to_om[norm(f'በጣም {am} ነኝ')] = f'Ani baay\'ee {om_l} dha'
                am_to_ti[norm(f'{am} ነኝ')] = f'ኣነ {ti} እየ'
                am_to_ti[norm(f'በጣም {am} ነኝ')] = f'ኣነ ብጣዕሚ {ti} እየ'
            else:
                am_to_om[norm(f'በጣም {am}')] = f'Baay\'ee {om_l}'
                am_to_om[norm(f'አሁን {am}')] = f'Amma {om_l}'
                am_to_om[norm(f'ዛሬ {am}')] = f'Har\'a {om_l}'

                am_to_ti[norm(f'በጣም {am}')] = f'ብጣዕሚ {ti}'
                am_to_ti[norm(f'አሁን {am}')] = f'ሕጂ {ti}'
                am_to_ti[norm(f'ዛሬ {am}')] = f'ሎሚ {ti}'

        elif wt == 'person':
            is_fem = am in FEM_PEOPLE
            cop = 'ነች' if is_fem else 'ነው'
            came = 'መጣች' if is_fem else 'መጣ'
            cop_ti = 'እያ' if is_fem else 'እዩ'
            came_ti = 'መጺኣ' if is_fem else 'መጺኡ'
            cop_om = 'jirti' if is_fem else 'jira'
            came_om = 'dhufte' if is_fem else 'dhufe'

            am_to_om[norm(f'{am} የት {cop}')] = f'{om} eessa {cop_om}?'
            am_to_om[norm(f'{am}ን እፈልጋለሁ')] = f'{om} nan barbaada'
            am_to_om[norm(f'{am}ን እወዳለሁ')] = f'{om} nan jaalladha'
            am_to_om[norm(f'{am} {came}')] = f'{om} {came_om}'

            am_to_ti[norm(f'{am} የት {cop}')] = f'{ti} ኣበይ {cop_ti}?'
            am_to_ti[norm(f'{am}ን እፈልጋለሁ')] = f'ን{ti} ይደሊ'
            am_to_ti[norm(f'{am}ን እወዳለሁ')] = f'ን{ti} ይፈቱ'
            am_to_ti[norm(f'{am} {came}')] = f'{ti} {came_ti}'

        elif wt == 'animal':
            am_to_om[norm(f'{am} አየሁ')] = f'{om} argeera'
            am_to_om[norm(f'{am} እወዳለሁ')] = f'{om} nan jaalladha'
            am_to_om[norm(f'{am} ቆንጆ ነው')] = f'{om} bareedaa dha'

            am_to_ti[norm(f'{am} አየሁ')] = f'{ti} ርእየ'
            am_to_ti[norm(f'{am} እወዳለሁ')] = f'{ti} ይፈቱ'
            am_to_ti[norm(f'{am} ቆንጆ ነው')] = f'{ti} ጽቡቕ እዩ'

        elif cs == 'actions' and wt == 'verb':
            if slug not in ('sleep', 'fell'):
                ti_inf = TI_CONJ_INF.get(slug, ti)
                am_to_om[norm(f'{am} እፈልጋለሁ')] = f'{om} nan barbaada'
                am_to_om[norm(f'{am} ወደድኩ')] = f'{om} nan jaalladha'
                am_to_om[norm(f'አሁን {am} እፈልጋለሁ')] = f'Amma {om_l} nan barbaada'

                am_to_ti[norm(f'{am} እፈልጋለሁ')] = f'{ti_inf} ይደሊ'
                am_to_ti[norm(f'{am} ወደድኩ')] = f'{ti_inf} ይፈቱ'
                am_to_ti[norm(f'አሁን {am} እፈልጋለሁ')] = f'ሕጂ {ti_inf} ይደሊ'

        elif wt == 'object':
            am_to_om[norm(f'{am} እፈልጋለሁ')] = f'{om} nan barbaada'
            am_to_om[norm(f'{am} አየሁ')] = f'{om} argeera'
            am_to_om[norm(f'እባክህ {am} ስጠኝ')] = f'Maaloo {om_l} naaf kenni'

            am_to_ti[norm(f'{am} እፈልጋለሁ')] = f'{ti} ይደሊ'
            am_to_ti[norm(f'{am} አየሁ')] = f'{ti} ርእየ'
            am_to_ti[norm(f'እባክህ {am} ስጠኝ')] = f'በጃኻ {ti} ሃበኒ'

bundled_text = BUNDLED_PATH.read_text(encoding='utf-8')
keys = [
    m.group(1).replace("\\'", "'")
    for m in re.finditer(r"  '([^']+)': 'audio/am/sent_[0-9a-f]+\.mp3',", bundled_text)
]

missing_om = [k for k in keys if k not in am_to_om]
missing_ti = [k for k in keys if k not in am_to_ti]
print(f'Total={len(keys)}, missing_om={len(missing_om)}, missing_ti={len(missing_ti)}')
if missing_om or missing_ti:
    print('OM missing:', missing_om[:10])
    print('TI missing:', missing_ti[:10])
    raise SystemExit(1)

lines = [
    '// GENERATED CODE - DO NOT MODIFY BY HAND.',
    '// Generated by tool/generate_om_ti_sentences.py',
    '',
    'const Map<String, String> kBundledSentenceOm = {',
]
for k in keys:
    ke = k.replace("'", "\\'")
    ve = am_to_om[k].replace("'", "\\'")
    lines.append(f"  '{ke}': '{ve}',")
lines.append('};')
lines.append('')
lines.append('const Map<String, String> kBundledSentenceTi = {')
for k in keys:
    ke = k.replace("'", "\\'")
    ve = am_to_ti[k].replace("'", "\\'")
    lines.append(f"  '{ke}': '{ve}',")
lines.append('};')

OUT_DART_PATH.write_text('\n'.join(lines) + '\n', encoding='utf-8')
print(f'Wrote {OUT_DART_PATH} ({len(keys)} entries for om and ti).')
