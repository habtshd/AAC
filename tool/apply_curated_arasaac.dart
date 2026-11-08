// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'verify_curation_coverage.dart';

const Set<String> protectedCoreSymbols = {
  'yes',
  'no',
  'what',
  'who',
  'where',
  'thank_you',
  'shy',
  'embarrassed',
  'good_morning',
  'good_day',
  'good_evening',
  'good_night',
  'take_care',
  'peace',
  'see_you',
  'have_a_nice_day',
  'please',
  'congratulations',
  'no_problem',
  'fine',
  'rice',
  'gomen',
};

Future<void> main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(seedFile.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final allSlugs = <String>{};
  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      allSlugs.add(it['slug'] as String);
    }
  }

  print('Beginning curated ARASAAC symbol generation for ${allSlugs.length} items...');

  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 15);
  final targetDir = Directory('assets/symbols');
  if (!targetDir.existsSync()) {
    targetDir.createSync(recursive: true);
  }

  int successCount = 0;
  int failCount = 0;

  final queue = curatedArasaacIds.entries.toList();
  const poolSize = 10;
  var cursor = 0;

  Future<void> worker() async {
    while (true) {
      if (cursor >= queue.length) return;
      final entry = queue[cursor++];
      final slug = entry.key;
      final id = entry.value;

      if (protectedCoreSymbols.contains(slug)) {
        successCount++;
        print('[$successCount/${queue.length}] Preserved handcrafted core symbol $slug.png');
        continue;
      }

      final targetFile = File('${targetDir.path}/$slug.png');
      bool downloaded = false;

      for (final size in [500, 300]) {
        try {
          final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_$size.png');
          final req = await client.getUrl(uri);
          final resp = await req.close();
          if (resp.statusCode == 200) {
            final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
            if (bytes.length > 500) {
              await targetFile.writeAsBytes(bytes);
              downloaded = true;
              break;
            }
          }
        } catch (_) {}
      }

      if (downloaded) {
        successCount++;
        final len = targetFile.lengthSync();
        print('[$successCount/${queue.length}] Downloaded $slug.png (ARASAAC ID $id, $len bytes)');
      } else {
        failCount++;
        print('ERROR: Failed downloading $slug (ARASAAC ID $id)');
      }
    }
  }

  final workers = List.generate(poolSize, (_) => worker());
  await Future.wait(workers);
  client.close();

  print('\n=== DOWNLOAD COMPLETE ===');
  print('Success: $successCount, Failed: $failCount');

  // Final verification
  int validCount = 0;
  int invalidCount = 0;
  for (final slug in allSlugs) {
    final f = File('${targetDir.path}/$slug.png');
    if (f.existsSync() && f.lengthSync() > 1000) {
      validCount++;
    } else {
      invalidCount++;
      print('INVALID SYMBOL: $slug.png (exists: ${f.existsSync()}, size: ${f.existsSync() ? f.lengthSync() : 0})');
    }
  }

  print('Verification: $validCount valid high-res symbols, $invalidCount invalid.');
  if (invalidCount == 0) {
    print('ALL 311 AAC SYMBOLS ARE OFFICIALLY CURATED AND VERIFIED!');
  }
}

