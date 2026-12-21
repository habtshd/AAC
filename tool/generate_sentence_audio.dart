// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

const Set<String> _drinkSlugs = {
  'water', 'milk', 'tea', 'juice', 'coffee', 'soda', 'tej', 'tella',
};

const Set<String> _femPeople = {
  'እናቴ', 'እህቴ', 'አክስቴ', 'ቤት አያቴ', 'ሴት ልጅ',
};

const Map<String, String> _bodyAccusative1sg = {
  'ራስ': 'ራሴን',
  'ሆድ': 'ሆዴን',
  'ጥርስ': 'ጥርሴን',
  'እጅ': 'እጄን',
  'እግር': 'እግሬን',
  'አፍ': 'አፌን',
  'አፍንጫ': 'አፍንጫዬን',
  'ዐይን': 'ዐይኔን',
  'ጆሮ': 'ጆሮዬን',
  'ክንድ': 'ክንዴን',
  'ጣት': 'ጣቴን',
  'ጉልበት': 'ጉልበቴን',
  'ጀርባ': 'ጀርባዬን',
  'ደረት': 'ደረቴን',
  'አንገት': 'አንገቴን',
  'ፊት': 'ፊቴን',
  'ትከሻ': 'ትከሻዬን',
  'የእግር ጣት': 'የእግር ጣቴን',
  'ምላስ': 'ምላሴን',
  'ክርን': 'ክርኔን',
};

String _fnv1aHex(String input) {
  var hash = 0x811c9dc5;
  for (final codeUnit in utf8.encode(input)) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String _normalize(String s) =>
    s.replaceAll('?', '').replaceAll('!', '').replaceAll(RegExp(r'\s+'), ' ').trim();

Future<void> main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(await seedFile.readAsString()) as Map<String, dynamic>;

  final sentences = <String>{
    // Empty bar & core defaults
    'ውሃ እፈልጋለሁ',
    'እንጀራ መብላት እፈልጋለሁ',
    'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
    'እባክህ እርዳኝ',
    'ደህና ነኝ አመሰግናለሁ',
    'ውሃ እና እንጀራ እፈልጋለሁ',

    // Questions
    'የት ነው',
    'የት እንሂድ',
    'መጸዳጃ ቤት የት ነው',
    'ቤት የት ነው',
    'ምን ነው',
    'ምን አለ',
    'ምን ተፈጠረ',
    'መቼ ነው',
    'መቼ እንሄዳለን',
    'ማን ነው',
    'ማን መጣ',
    'ለምን አይሆንም',
    'ለምን ነው',
    'እንዴት ነህ',
    'እንዴት ነሽ',
    'እንዴት ነው',

    // Greetings & feelings key combos
    'ሰላም ደህና ነህ',
    'ሰላም እንደምን ነህ',
    'በጣም አመሰግናለሁ',
    'አመሰግናለሁ ደህና ሁን',
    'ራበኝ እንጀራ መብላት እፈልጋለሁ',
    'ራበኝ ምሳ እፈልጋለሁ',
    'ጠማኝ ውሃ እፈልጋለሁ',
    'ጠማኝ ውሃ መጠጣት እፈልጋለሁ',
    'ደከመኝ መተኛት እፈልጋለሁ',
    'እንቅልፌ መጣ መተኛት እፈልጋለሁ',
    'ፈራሁኝ እባክህ እርዳኝ',
    'ተጨነኩ እባክህ እርዳኝ',
  };

  for (final cat in data['categories'] as List<dynamic>) {
    final catMap = cat as Map<String, dynamic>;
    final catSlug = catMap['slug'] as String;
    for (final it in catMap['items'] as List<dynamic>) {
      final item = it as Map<String, dynamic>;
      final slug = item['slug'] as String;
      final am = (item['am'] as String).trim();
      final wt = item['word_type'] as String?;

      if (wt == 'food') {
        sentences.add('$am እፈልጋለሁ');
        if (_drinkSlugs.contains(slug)) {
          sentences.add('$am መጠጣት እፈልጋለሁ');
          sentences.add('$am ጠጣሁ');
        } else {
          sentences.add('$am መብላት እፈልጋለሁ');
          sentences.add('$am በላሁ');
        }
        sentences.add('እባክህ $am ስጠኝ');
      } else if (wt == 'place') {
        sentences.add('ወደ $am መሄድ እፈልጋለሁ');
        sentences.add('ወደ $am ሄድኩኝ');
        sentences.add('ወደ $am እንሂድ');
        sentences.add('$am የት ነው');
      } else if (wt == 'body') {
        if (slug == 'bandage') {
          sentences.add('ፋሻ እፈልጋለሁ');
          sentences.add('እባክህ ፋሻ ስጠኝ');
        } else if (slug == 'fever' || slug == 'pain') {
          sentences.add('$am አለኝ');
          sentences.add('$am አለኝ እባክህ እርዳኝ');
        } else if (slug == 'injection') {
          sentences.add('መርፌ እፈራለሁ');
          sentences.add('መርፌ አልፈልግም');
        } else if (slug == 'sick' || slug == 'hot' || slug == 'cold') {
          sentences.add('$am እባክህ እርዳኝ');
          sentences.add('በጣም $am');
          sentences.add('አሁን $am');
        } else {
          final acc = _bodyAccusative1sg[am] ?? am;
          sentences.add('$acc አመመኝ');
          sentences.add('$acc አመመኝ መድሃኒት እፈልጋለሁ');
          sentences.add('$acc አመመኝ እባክህ እርዳኝ');
        }
      } else if (wt == 'feeling') {
        if (slug == 'brave' || slug == 'lonely') {
          sentences.add('$am ነኝ');
          sentences.add('በጣም $am ነኝ');
        } else {
          sentences.add('በጣም $am');
          sentences.add('አሁን $am');
          sentences.add('ዛሬ $am');
        }
      } else if (wt == 'person') {
        final isFem = _femPeople.contains(am);
        sentences.add('$am የት ${isFem ? 'ነች' : 'ነው'}');
        sentences.add('${am}ን እፈልጋለሁ');
        sentences.add('${am}ን እወዳለሁ');
        sentences.add('$am ${isFem ? 'መጣች' : 'መጣ'}');
      } else if (wt == 'animal') {
        if (const {'dog', 'cat', 'goat', 'chicken_animal'}.contains(slug)) {
          sentences.add('$am እፈልጋለሁ');
        }
        sentences.add('$am አየሁ');
        sentences.add('$am እወዳለሁ');
        sentences.add('$am ቆንጆ ነው');
      } else if (catSlug == 'actions' && wt == 'verb') {
        if (slug != 'sleep' && slug != 'fell') {
          sentences.add('$am እፈልጋለሁ');
          sentences.add('$am ወደድኩ');
          sentences.add('አሁን $am እፈልጋለሁ');
        }
      } else if (wt == 'object') {
        sentences.add('$am እፈልጋለሁ');
        sentences.add('$am አየሁ');
        sentences.add('እባክህ $am ስጠኝ');
      }
    }
  }

  final outputDir = Directory('assets/audio/am');
  if (!outputDir.existsSync()) {
    outputDir.createSync(recursive: true);
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  final bundledMap = <String, String>{};
  var generated = 0;
  var skipped = 0;
  var failed = 0;

  final list = sentences.map(_normalize).where((s) => s.isNotEmpty).toSet().toList();
  print('Total target sentences: ${list.length}');

  for (var i = 0; i < list.length; i++) {
    final text = list[i];
    final key = 'sent_${_fnv1aHex(text)}';
    final relPath = 'audio/am/$key.mp3';
    final file = File('assets/$relPath');

    if (file.existsSync() && file.lengthSync() > 500) {
      bundledMap[text] = relPath;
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
            bundledMap[text] = relPath;
            ok = true;
            generated++;
            break;
          }
        }
      } catch (_) {}
      await Future.delayed(Duration(milliseconds: 400 * attempt));
    }

    if (!ok) {
      failed++;
      print('FAILED: $text');
    }
    if ((i + 1) % 50 == 0 || i + 1 == list.length) {
      print('[${i + 1}/${list.length}] generated=$generated skipped=$skipped failed=$failed');
    }
    await Future.delayed(const Duration(milliseconds: 100));
  }

  client.close();

  // Write deterministic Dart lookup map
  final buf = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Generated by tool/generate_sentence_audio.dart')
    ..writeln()
    ..writeln('const Map<String, String> kBundledSentenceAudio = {');
  final sortedKeys = bundledMap.keys.toList()..sort();
  for (final k in sortedKeys) {
    final escaped = k.replaceAll("'", "\\'");
    buf.writeln("  '$escaped': '${bundledMap[k]}',");
  }
  buf.writeln('};');

  await File('lib/services/bundled_sentences.dart').writeAsString(buf.toString());
  print('Wrote lib/services/bundled_sentences.dart (${bundledMap.length} entries).');
}
