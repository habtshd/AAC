// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  for (final cat in categories) {
    print('Category: ${cat['slug']} (${cat['name_am']} / ${cat['name_en']})');
    final subcats = cat['subcategories'] as List;
    for (final s in subcats) {
      print('  - ${s['slug']}: ${s['name_am']} (${s['name_en']})');
    }
  }
}

