// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import '../tool/verify_curation_coverage.dart';

Future<void> main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(seedFile.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final itemMeta = <String, Map<String, dynamic>>{};
  for (final cat in categories) {
    final catSlug = cat['slug'] as String;
    for (final it in (cat['items'] as List<dynamic>)) {
      final m = Map<String, dynamic>.from(it as Map);
      m['category'] = catSlug;
      itemMeta[m['slug'] as String] = m;
    }
  }

  final uniqueIds = curatedArasaacIds.values.toSet().toList();
  print('Checking ${uniqueIds.length} unique ARASAAC IDs across ${curatedArasaacIds.length} slugs...');

  final idKeywords = <int, List<String>>{};
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 15);

  var cursor = 0;
  Future<void> worker() async {
    while (true) {
      if (cursor >= uniqueIds.length) return;
      final id = uniqueIds[cursor++];
      try {
        final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/$id');
        final req = await client.getUrl(uri);
        final resp = await req.close();
        if (resp.statusCode == 200) {
          final body = await resp.transform(utf8.decoder).join();
          final json = jsonDecode(body) as Map<String, dynamic>;
          final kws = (json['keywords'] as List?)
                  ?.map((k) => (k['keyword'] as String? ?? '').toLowerCase())
                  .where((s) => s.isNotEmpty)
                  .toList() ??
              [];
          idKeywords[id] = kws;
        } else {
          idKeywords[id] = ['HTTP_${resp.statusCode}'];
        }
      } catch (e) {
        idKeywords[id] = ['ERR'];
      }
    }
  }

  await Future.wait(List.generate(15, (_) => worker()));
  client.close();

  final reportLines = <String>[];
  for (final entry in curatedArasaacIds.entries) {
    final slug = entry.key;
    final id = entry.value;
    final meta = itemMeta[slug];
    final en = meta?['en'] ?? slug;
    final cat = meta?['category'] ?? '?';
    final sub = meta?['subcategory'] ?? '?';
    final kws = idKeywords[id] ?? ['UNKNOWN'];
    reportLines.add('$cat/$sub | $slug ("$en") -> ID $id : ${kws.join(", ")}');
  }

  await File('scratch/arasaac_keyword_audit.txt').writeAsString(reportLines.join('\n'));
  print('Wrote scratch/arasaac_keyword_audit.txt (${reportLines.length} lines)');
}
