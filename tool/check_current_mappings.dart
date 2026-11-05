// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'download_all_arasaac.dart';

void main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(await seedFile.readAsString()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final items = <Map<String, dynamic>>[];
  final seenSlugs = <String>{};

  for (final cat in categories) {
    final catSlug = cat['slug'] as String;
    for (final item in (cat['items'] as List<dynamic>)) {
      final slug = item['slug'] as String;
      if (!seenSlugs.contains(slug)) {
        seenSlugs.add(slug);
        items.add({
          'slug': slug,
          'am': item['am'],
          'en': item['en'],
          'cat': catSlug,
        });
      }
    }
  }

  final client = HttpClient();
  final out = StringBuffer();

  for (final it in items) {
    final slug = it['slug'] as String;
    final en = it['en'] as String?;
    final term = getSearchTerm(slug, en);
    
    // search ARASAAC
    final id = await searchArasaac(client, term);
    if (id == null) {
      out.writeln('NOT_FOUND: $slug | en="$en" | term="$term"');
    } else {
      // fetch details
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/$id');
      try {
        final req = await client.getUrl(uri);
        final resp = await req.close();
        if (resp.statusCode == 200) {
          final body = await resp.transform(utf8.decoder).join();
          final json = jsonDecode(body) as Map<String, dynamic>;
          final kws = (json['keywords'] as List<dynamic>?)?.map((k) => k['keyword']).take(3).toList() ?? [];
          final cats = (json['categories'] as List<dynamic>?)?.take(2).toList() ?? [];
          out.writeln('$slug ($id) => term="$term" | kws=$kws | cats=$cats');
        } else {
          out.writeln('$slug ($id) => HTTP ${resp.statusCode}');
        }
      } catch (e) {
        out.writeln('$slug ($id) => Error $e');
      }
    }
  }
  client.close();

  await File('tool/mapping_audit.txt').writeAsString(out.toString());
  print('Saved tool/mapping_audit.txt');
}

