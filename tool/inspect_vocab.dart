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
    print('\n=== Category: ${cat['slug']} (${items.length} items) ===');
    final slugs = items.map((i) => i['slug'] as String).toList();
    print(slugs.join(', '));
  }
}
