// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(await seedFile.readAsString()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final itemsToGenerate = <String, String>{};
  final slugOccurrences = <String, int>{};

  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final rawSlug = it['slug'] as String;
      final text = (it['tts_text'] ?? it['am']) as String;
      itemsToGenerate[rawSlug] = text;
      slugOccurrences[rawSlug] = (slugOccurrences[rawSlug] ?? 0) + 1;

      final related = (it['related'] as List<dynamic>?) ?? const [];
      for (var i = 0; i < related.length; i++) {
        final rel = related[i] as Map<String, dynamic>;
        final relSlug = '${rawSlug}_rel_$i';
        final relText = rel['am'] as String;
        itemsToGenerate[relSlug] = relText;
      }
    }
  }

  final responses = (data['response_items'] as List<dynamic>?) ?? const [];
  for (final resp in responses) {
    final rawSlug = resp['slug'] as String;
    final text = (resp['tts_text'] ?? resp['am']) as String;
    itemsToGenerate[rawSlug] = text;
    slugOccurrences[rawSlug] = (slugOccurrences[rawSlug] ?? 0) + 1;
  }
  itemsToGenerate['pain_shortcut'] = 'አመመኝ';

  print('Found ${itemsToGenerate.length} distinct item slugs across ${categories.length} categories.');

  final outputDir = Directory('assets/audio/am');
  if (!outputDir.existsSync()) {
    outputDir.createSync(recursive: true);
  }

  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 10);

  var index = 0;
  var successCount = 0;
  var skippedCount = 0;
  var failedCount = 0;

  for (final entry in itemsToGenerate.entries) {
    index++;
    final rawSlug = entry.key;
    final text = entry.value;
    final targetFile = File('assets/audio/am/$rawSlug.mp3');

    if (targetFile.existsSync() && targetFile.lengthSync() > 1000) {
      skippedCount++;
      if (index % 50 == 0 || index == itemsToGenerate.length) {
        print('[$index/${itemsToGenerate.length}] $rawSlug.mp3 already exists, skipping.');
      }
      continue;
    }

    var success = false;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final encoded = Uri.encodeComponent(text);
        final uri = Uri.parse(
            'https://translate.google.com/translate_tts?ie=UTF-8&q=$encoded&tl=am&client=tw-ob');
        final req = await client.getUrl(uri);
        req.headers.set('User-Agent',
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36');
        final resp = await req.close();

        if (resp.statusCode == 200) {
          final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
          if (bytes.length > 500) {
            await targetFile.writeAsBytes(bytes);
            success = true;
            successCount++;
            if (index % 20 == 0 || index == itemsToGenerate.length) {
              print('[$index/${itemsToGenerate.length}] Generated $rawSlug.mp3 for "$text" (${bytes.length} bytes)');
            }
            break;
          }
        } else if (resp.statusCode == 429) {
          print('Rate limited on $rawSlug ("$text"), backing off ${attempt * 2}s...');
          await Future.delayed(Duration(seconds: attempt * 2));
        } else {
          print('HTTP error ${resp.statusCode} on $rawSlug ("$text")');
        }
      } catch (e) {
        print('Error on $rawSlug attempt $attempt: $e');
        await Future.delayed(Duration(seconds: attempt));
      }
    }

    if (!success) {
      failedCount++;
      print('FAILED to generate audio for $rawSlug ("$text")');
    }

    // Polite delay between requests to avoid rate limiting
    await Future.delayed(const Duration(milliseconds: 250));
  }

  client.close();
  print('=== Audio Generation Complete ===');
  print('Total items: ${itemsToGenerate.length}');
  print('Generated: $successCount');
  print('Skipped (already existed): $skippedCount');
  print('Failed: $failedCount');
}

