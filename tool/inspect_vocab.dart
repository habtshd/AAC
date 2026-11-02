// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;
  final uniqueSlugs = <String, String>{};

  for (final cat in categories) {
    for (final it in (cat['items'] as List)) {
      uniqueSlugs[it['slug'] as String] = '${it['am']} (${it['en']})';
    }
  }

  print('Total categories: ${categories.length}');
  print('Unique slugs count: ${uniqueSlugs.length}\n');
  final sortedKeys = uniqueSlugs.keys.toList()..sort();
  for (final k in sortedKeys) {
    print('$k: ${uniqueSlugs[k]}');
  }
}
