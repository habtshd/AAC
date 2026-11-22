// ignore_for_file: avoid_print
import 'dart:io';

const Map<String, String> kGrammarAudioWords = {
  // Conjunctions & Prepositions
  'gram_and': 'እና',
  'gram_wede': 'ወደ',
  'gram_ke': 'ከ',
  'gram_be': 'በ',
  'gram_le': 'ለ',
  'gram_gar': 'ጋር',
  'gram_lay': 'ላይ',
  'gram_wist': 'ውስጥ',

  // Pronouns
  'gram_ene': 'እኔ',
  'gram_ante': 'አንተ',
  'gram_anchi': 'አንቺ',
  'gram_egna': 'እኛ',
  'gram_esu': 'እሱ',
  'gram_eswa': 'እሷ',
  'gram_enante': 'እናንተ',
  'gram_enesu': 'እነሱ',

  // Copulas, Politeness & Modifiers
  'gram_new': 'ነው',
  'gram_nech': 'ነች',
  'gram_negn': 'ነኝ',
  'gram_neh': 'ነህ',
  'gram_nesh': 'ነሽ',
  'gram_ale': 'አለ',
  'gram_betam': 'በጣም',
  'gram_ebakih': 'እባክህ',
  'gram_ebakish': 'እባክሽ',
  'gram_sitegn': 'ስጠኝ',
  'gram_dehna': 'ደህና',
  'gram_dehna_negn': 'ደህና ነኝ',
  'gram_dehna_neh': 'ደህና ነህ',
  'gram_dehna_hun': 'ደህና ሁን',
  'gram_endemin_neh': 'እንደምን ነህ',
  'gram_ayhonim': 'አይሆንም',

  // Verbs & Conjugations
  'gram_metegnat': 'መተኛት',
  'gram_tefetere': 'ተፈጠረ',
  'gram_enhid': 'እንሂድ',
  'gram_enhedalen': 'እንሄዳለን',
  'gram_meta': 'መጣ',
  'gram_metach': 'መጣች',
  'gram_teta': 'ጠጣ',
  'gram_techi': 'ጠጪ',
  'gram_tifelgaleh': 'ትፈልጋለህ',
  'gram_tifelgiyalesh': 'ትፈልጊያለሽ',

  // Body Accusatives
  'gram_rasen': 'ራሴን',
  'gram_hoden': 'ሆዴን',
  'gram_tirsen': 'ጥርሴን',
  'gram_ejen': 'እጄን',
  'gram_egren': 'እግሬን',
  'gram_afen': 'አፌን',
  'gram_afinchayen': 'አፍንጫዬን',
  'gram_aynen': 'ዐይኔን',
  'gram_joroyen': 'ጆሮዬን',
  'gram_kinden': 'ክንዴን',
  'gram_taten': 'ጣቴን',
  'gram_gulbeten': 'ጉልበቴን',
  'gram_jerbayen': 'ጀርባዬን',
  'gram_dereten': 'ደረቴን',
  'gram_angeten': 'አንገቴን',

  // People Accusatives
  'gram_enaten': 'እናቴን',
  'gram_abaten': 'አባቴን',
  'gram_wendimen': 'ወንድሜን',
  'gram_ehten': 'እህቴን',
  'gram_agoten': 'አጎቴን',
  'gram_akisten': 'አክስቴን',
  'gram_bet_ayaten': 'ቤት አያቴን',
  'gram_wend_ayaten': 'ወንድ አያቴን',
  'gram_doctorn': 'ዶክተርን',
};

Future<void> main() async {
  final outputDir = Directory('assets/audio/am');
  if (!outputDir.existsSync()) {
    outputDir.createSync(recursive: true);
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  var generated = 0;
  var skipped = 0;
  var failed = 0;

  for (final entry in kGrammarAudioWords.entries) {
    final slug = entry.key;
    final text = entry.value;
    final file = File('assets/audio/am/$slug.mp3');

    if (file.existsSync() && file.lengthSync() > 500) {
      skipped++;
      continue;
    }

    var ok = false;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final encoded = Uri.encodeComponent(text);
        final uri = Uri.parse(
            'https://translate.google.com/translate_tts?ie=UTF-8&q=$encoded&tl=am&client=tw-ob');
        final req = await client.getUrl(uri);
        req.headers.set('User-Agent',
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36');
        final resp = await req.close();
        if (resp.statusCode == 200) {
          final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
          if (bytes.length > 500) {
            await file.writeAsBytes(bytes);
            ok = true;
            generated++;
            break;
          }
        }
      } catch (_) {}
      await Future.delayed(Duration(milliseconds: 500 * attempt));
    }

    if (!ok) {
      failed++;
      print('FAILED: $slug ($text)');
    }
    await Future.delayed(const Duration(milliseconds: 150));
  }

  client.close();
  print(
      'Grammar audio complete: generated=$generated, skipped=$skipped, failed=$failed (total=${kGrammarAudioWords.length})');
}
