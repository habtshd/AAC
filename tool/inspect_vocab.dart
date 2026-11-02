// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  print('Current categories (${categories.length}):');
  for (final cat in categories) {
    final items = cat['items'] as List;
    print('- slug: ${cat['slug']}, name_am: ${cat['name_am']}, name_en: ${cat['name_en']}, items: ${items.length}');
    if (items.length < 10) {
      for (final item in items) {
        print('    * ${item['slug']}: ${item['label_am']} (${item['label_en']})');
      }
    }
  }
}
