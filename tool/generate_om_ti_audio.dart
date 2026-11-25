// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:ethiopian_aac/services/bundled_sentences.dart';
import 'package:ethiopian_aac/services/bundled_sentences_i18n.dart';

const String _apiKey =
    'sk_931aa2d7-da3c-421d-93a0-039361612570_776a7a352cb66a6597866eeacdd8757204cf403c492af0286a347fdd308ef962';

String _fnv1aHex(String input) {
  var hash = 0x811c9dc5;
  for (final codeUnit in utf8.encode(input)) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String _cleanSpoken(String raw) =>
    raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();

String _cleanToken(String raw) =>
    raw.replaceAll(RegExp(r'[?.,!()፣]'), '').trim();

Future<({bool ok, double? creditsLeft, bool outOfCredits})> _generateClip({
  required HttpClient client,
  required String lang,
  required String voiceId,
  required String text,
  required File outFile,
}) async {
  if (outFile.existsSync() && outFile.lengthSync() > 500) {
    return (ok: true, creditsLeft: null, outOfCredits: false);
  }

  for (var attempt = 1; attempt <= 3; attempt++) {
    try {
      final request = await client.postUrl(
        Uri.parse('https://api.addisassistant.com/api/v1/voice/generations'),
      );
      request.headers.set('x-api-key', _apiKey);
      request.headers.set('Content-Type', 'application/json; charset=utf-8');

      final payload = jsonEncode({
        'client_request_id':
            'aac_${lang}_${outFile.uri.pathSegments.last}_${DateTime.now().millisecondsSinceEpoch}',
        'voice_id': voiceId,
        'language': lang,
        'text': text,
        'output_format': 'mp3_44100',
      });
      request.add(utf8.encode(payload));

      final response = await request.close();
      final bodyStr = await response.transform(utf8.decoder).join();
      if (response.statusCode == 200 || response.statusCode == 201) {
        final respJson = jsonDecode(bodyStr) as Map<String, dynamic>;
        final dataMap = respJson['data'] as Map<String, dynamic>;
        final audioUri = dataMap['audio'] as String;
        final base64Str = audioUri.substring(audioUri.indexOf(',') + 1);
        final audioBytes = base64Decode(base64Str);
        outFile.writeAsBytesSync(audioBytes);
        final creditsLeft =
            (dataMap['usage']?['credits_remaining'] as num?)?.toDouble();
        return (ok: true, creditsLeft: creditsLeft, outOfCredits: false);
      } else {
        print('  [Attempt $attempt] HTTP ${response.statusCode} ($lang "$text"): $bodyStr');
        if (response.statusCode == 402 ||
            bodyStr.toLowerCase().contains('insufficient') ||
            bodyStr.toLowerCase().contains('credit')) {
          return (ok: false, creditsLeft: 0.0, outOfCredits: true);
        }
      }
    } catch (e) {
      print('  [Attempt $attempt] Error ($lang "$text"): $e');
    }
    await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
  }
  return (ok: false, creditsLeft: null, outOfCredits: false);
}

Future<void> main() async {
  final seed = jsonDecode(File('assets/seed/vocabulary.json').readAsStringSync())
      as Map<String, dynamic>;

  final omDir = Directory('assets/audio/om')..createSync(recursive: true);
  final tiDir = Directory('assets/audio/ti')..createSync(recursive: true);

  final omJobs = <({String slug, String text})>[];
  final tiJobs = <({String slug, String text})>[];
  final omVocabWords = <String>{};
  final tiVocabWords = <String>{};

  void addVocabWords(Set<String> set, String phrase) {
    final cleaned = _cleanSpoken(phrase).toLowerCase();
    set.add(cleaned);
    for (final w in cleaned.split(RegExp(r'\s+'))) {
      final t = _cleanToken(w);
      if (t.isNotEmpty) set.add(t);
    }
  }

  // 1. Vocabulary items
  final seenSlugs = <String>{};
  for (final cat in seed['categories'] as List<dynamic>) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      if (!seenSlugs.add(slug)) continue;
      final om = _cleanSpoken((it['om'] ?? '') as String);
      final ti = _cleanSpoken((it['ti'] ?? '') as String);
      if (om.isNotEmpty) {
        omJobs.add((slug: slug, text: om));
        addVocabWords(omVocabWords, om);
      }
      if (ti.isNotEmpty) {
        tiJobs.add((slug: slug, text: ti));
        addVocabWords(tiVocabWords, ti);
      }
    }
  }

  // 2. Response panel & emergency items
  const responses = [
    (slug: 'resp_yes', om: 'Eeyyee', ti: 'እወ'),
    (slug: 'resp_no', om: 'Lakki', ti: 'ኣይፋል'),
    (slug: 'resp_is', om: 'Dha', ti: 'እዩ'),
    (slug: 'resp_is_not', om: 'Miti', ti: 'ኣይኮነን'),
    (slug: 'resp_ok', om: 'Tole', ti: 'ሕራይ'),
    (slug: 'resp_why', om: 'Maaliif', ti: 'ስለምንታይ'),
    (slug: 'pain_shortcut', om: 'Na dhukkube', ti: 'ኣሕሚሙኒ'),
    (slug: 'help_me', om: 'Na gargaaraa!', ti: 'ሓግዙኒ!'),
  ];
  for (final r in responses) {
    omJobs.add((slug: r.slug, text: r.om));
    tiJobs.add((slug: r.slug, text: r.ti));
    addVocabWords(omVocabWords, r.om);
    addVocabWords(tiVocabWords, r.ti);
  }

  // 3. Related forms
  for (final cat in seed['categories'] as List<dynamic>) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      final related = (it['related'] as List<dynamic>?) ?? const [];
      for (var i = 0; i < related.length; i++) {
        final rel = related[i] as Map<String, dynamic>;
        final relSlug = '${slug}_rel_$i';
        final om = _cleanSpoken((rel['om'] ?? '') as String);
        final ti = _cleanSpoken((rel['ti'] ?? '') as String);
        if (om.isNotEmpty) {
          omJobs.add((slug: relSlug, text: om));
          addVocabWords(omVocabWords, om);
        }
        if (ti.isNotEmpty) {
          tiJobs.add((slug: relSlug, text: ti));
          addVocabWords(tiVocabWords, ti);
        }
      }
    }
  }

  // 4. Extra grammar/sentence tokens so every word in predicted sentences has real audio
  final omGrammarMap = <String, String>{}; // lowercase token -> slug
  final tiGrammarMap = <String, String>{};
  final omExtraSeen = <String>{};
  final tiExtraSeen = <String>{};

  for (final s in kBundledSentenceOm.values) {
    for (final rawW in s.split(RegExp(r'\s+'))) {
      final w = _cleanToken(rawW);
      if (w.isEmpty) continue;
      final lower = w.toLowerCase();
      if (!omVocabWords.contains(lower) && omExtraSeen.add(lower)) {
        final gSlug = 'gram_${_fnv1aHex(lower)}';
        omGrammarMap[lower] = gSlug;
        omJobs.add((slug: gSlug, text: w));
      }
    }
  }
  for (final s in kBundledSentenceTi.values) {
    for (final rawW in s.split(RegExp(r'\s+'))) {
      final w = _cleanToken(rawW);
      if (w.isEmpty) continue;
      if (!tiVocabWords.contains(w) && tiExtraSeen.add(w)) {
        final gSlug = 'gram_${_fnv1aHex(w)}';
        tiGrammarMap[w] = gSlug;
        tiJobs.add((slug: gSlug, text: w));
      }
    }
  }

  // Write deterministic grammar token lookup map for runtime PredictionService
  final gramBuf = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Generated by tool/generate_om_ti_audio.dart')
    ..writeln()
    ..writeln('const Map<String, String> kOromoGrammarAudioSlug = {');
  for (final k in omGrammarMap.keys.toList()..sort()) {
    final ek = k.replaceAll("'", "\\'");
    gramBuf.writeln("  '$ek': '${omGrammarMap[k]}',");
  }
  gramBuf.writeln('};');
  gramBuf.writeln();
  gramBuf.writeln('const Map<String, String> kTigrignaGrammarAudioSlug = {');
  for (final k in tiGrammarMap.keys.toList()..sort()) {
    final ek = k.replaceAll("'", "\\'");
    gramBuf.writeln("  '$ek': '${tiGrammarMap[k]}',");
  }
  gramBuf.writeln('};');
  File('lib/services/localized_grammar_audio.dart')
      .writeAsStringSync(gramBuf.toString());

  print('Planned clips: OM=${omJobs.length}, TI=${tiJobs.length}');

  final client = HttpClient();
  double? lastCredits;
  var stopDueToCredits = false;

  Future<void> runBatch(
    String lang,
    String voiceId,
    Directory dir,
    List<({String slug, String text})> jobs,
  ) async {
    var gen = 0;
    var skip = 0;
    var fail = 0;
    for (var i = 0; i < jobs.length; i++) {
      if (stopDueToCredits) break;
      final j = jobs[i];
      final outFile = File('${dir.path}/${j.slug}.mp3');
      final existed = outFile.existsSync() && outFile.lengthSync() > 500;
      final res = await _generateClip(
        client: client,
        lang: lang,
        voiceId: voiceId,
        text: j.text,
        outFile: outFile,
      );
      if (res.outOfCredits) {
        stopDueToCredits = true;
        print('Stopped $lang due to insufficient credits.');
        break;
      }
      if (res.ok) {
        if (existed) {
          skip++;
        } else {
          gen++;
        }
      } else {
        fail++;
      }
      if (res.creditsLeft != null) {
        lastCredits = res.creditsLeft;
      }
      if (!existed && (gen % 25 == 0 || i == jobs.length - 1)) {
        print('[$lang ${i + 1}/${jobs.length}] gen=$gen skip=$skip fail=$fail credits=$lastCredits ETB');
      }
      if (!existed) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
    print('Finished $lang words/grammar: gen=$gen skip=$skip fail=$fail credits=$lastCredits ETB');
  }

  await runBatch('om', 'om-ayyaantuu', omDir, omJobs);
  await runBatch('ti', 'ti-freweyni', tiDir, tiJobs);

  // 5. With remaining credits, generate top starter sentences as single clips
  if (!stopDueToCredits && (lastCredits == null || lastCredits! > 2.0)) {
    const priorityStarterAm = [
      'ውሃ እፈልጋለሁ',
      'እንጀራ መብላት እፈልጋለሁ',
      'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
      'እባክህ እርዳኝ',
      'ደህና ነኝ አመሰግናለሁ',
      'ራበኝ እንጀራ መብላት እፈልጋለሁ',
      'ጠማኝ ውሃ እፈልጋለሁ',
      'ደከመኝ መተኛት እፈልጋለሁ',
      'ራሴን አመመኝ',
      'ሆዴን አመመኝ',
      'ትኩሳት አለኝ',
      'ህመም አለኝ',
      'እናቴን እፈልጋለሁ',
      'አባቴን እፈልጋለሁ',
      'ወንድሜን እፈልጋለሁ',
      'እህቴን እፈልጋለሁ',
      'ወደ ቤት መሄድ እፈልጋለሁ',
      'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ',
      'ወደ ሆስፒታል መሄድ እፈልጋለሁ',
      'መጫወት እፈልጋለሁ',
      'ሰላም ደህና ነህ',
      'በጣም አመሰግናለሁ',
      'አመሰግናለሁ ደህና ሁን',
    ];
    for (final am in priorityStarterAm) {
      if (stopDueToCredits || (lastCredits != null && lastCredits! < 1.5)) break;
      final amPath = kBundledSentenceAudio[am];
      if (amPath == null) continue;
      final baseName = amPath.split('/').last.replaceAll('.mp3', '');
      final omText = kBundledSentenceOm[am];
      final tiText = kBundledSentenceTi[am];
      if (omText != null) {
        final r = await _generateClip(
          client: client,
          lang: 'om',
          voiceId: 'om-ayyaantuu',
          text: omText,
          outFile: File('${omDir.path}/$baseName.mp3'),
        );
        if (r.outOfCredits) stopDueToCredits = true;
        if (r.creditsLeft != null) lastCredits = r.creditsLeft;
      }
      if (!stopDueToCredits && tiText != null && (lastCredits == null || lastCredits! >= 1.5)) {
        final r = await _generateClip(
          client: client,
          lang: 'ti',
          voiceId: 'ti-freweyni',
          text: tiText,
          outFile: File('${tiDir.path}/$baseName.mp3'),
        );
        if (r.outOfCredits) stopDueToCredits = true;
        if (r.creditsLeft != null) lastCredits = r.creditsLeft;
      }
    }
    print('Starter sentences complete. Credits left: $lastCredits ETB');
  }

  client.close();
}
