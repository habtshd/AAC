// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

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

  print('Unique vocabulary items: ${items.length}');
  
  // Check which symbol files exist and their size
  int missing = 0;
  int small = 0;
  for (final it in items) {
    final f = File('assets/symbols/${it['slug']}.png');
    if (!f.existsSync()) {
      print('MISSING: ${it['slug']} (${it['en']})');
      missing++;
    } else {
      final len = f.lengthSync();
      if (len < 1000) {
        print('SMALL (<1KB): ${it['slug']} (${it['en']}) size=$len');
        small++;
      }
    }
  }

  print('Summary: Total=${items.length}, Missing=$missing, Small=$small');
}

